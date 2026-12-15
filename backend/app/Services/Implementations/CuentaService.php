<?php

namespace App\Services\Implementations;

use App\Enums\TipoAbono;
use App\Enums\TipoCaja;
use App\Enums\TipoContacto;
use App\Enums\TipoPago;
use App\Models\Abono;
use App\Models\Caja;
use App\Models\Contacto;
use App\Models\Deuda;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\CajaRepositoryInterface;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\CuentaServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use Illuminate\Database\Eloquent\Collection as EloquentCollection;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CuentaService implements CuentaServiceInterface
{
    public function __construct(
        private readonly CuentaRepositoryInterface $cuentas,
        private readonly ContactoServiceInterface $contactos,
        private readonly MedioPagoServiceInterface $mediosPago,
        private readonly CajaServiceInterface $cajas,
        private readonly CajaRepositoryInterface $turnos,
    ) {}

    public function pendientes(TipoAbono $tipo): array
    {
        $documentos = $this->documentos($tipo);

        return [
            'total' => round($documentos->sum('saldo'), 2),
            // Primero quien más debe.
            'cuentas' => $this->porPersona($documentos)->sortByDesc('saldo')->values()->all(),
            // Clientes que dejaron plata por adelantado.
            ...($tipo === TipoAbono::Cobro ? ['a_favor' => $this->aFavor()] : []),
        ];
    }

    /** @return array<int, array<string, mixed>> */
    private function aFavor(): array
    {
        $saldos = $this->cuentas->saldosAFavor();

        return Contacto::whereKey(array_keys($saldos))->orderBy('nombre')->get()
            ->map(fn (Contacto $c) => [
                'contacto' => $c->only(['id', 'nombre', 'documento', 'telefono']),
                'saldo' => $saldos[$c->id],
            ])->values()->all();
    }

    public function saldadas(TipoAbono $tipo): array
    {
        $documentos = $this->formato($tipo, $this->cuentas->saldados($tipo));

        return [
            'total' => round($documentos->sum('pagado'), 2),
            'cuentas' => $this->porPersona($documentos)->values()->all(),
        ];
    }

    /**
     * @param  Collection<int, array<string, mixed>>  $documentos
     * @return Collection<int|string, array<string, mixed>>
     */
    private function porPersona(Collection $documentos): Collection
    {
        $personas = Contacto::whereKey($documentos->pluck('contacto_id')->filter()->unique())->get()->keyBy('id');

        return $documentos
            ->groupBy('contacto_id')
            ->map(function (Collection $suyos, int|string $id) use ($personas) {
                $persona = $personas->get((int) $id);

                return [
                    'contacto' => [
                        'id' => $persona?->id,
                        'nombre' => $persona?->nombre ?? 'Sin nombre',
                        'documento' => $persona?->documento,
                        'telefono' => $persona?->telefono,
                    ],
                    'saldo' => round($suyos->sum('saldo'), 2),
                    'documentos' => $suyos->values()->all(),
                ];
            });
    }

    public function abonar(User $usuario, TipoAbono $tipo, array $data): void
    {
        $cobro = $tipo === TipoAbono::Cobro;
        $persona = $this->contactos->exigir(
            $cobro ? TipoContacto::Cliente : TipoContacto::Proveedor,
            (int) $data['contacto_id'],
            'contacto_id',
        );
        $medio = $this->mediosPago->paraCobrar($usuario, (int) $data['medio_pago_id']);

        if ($medio->tipo === TipoPago::Credito) {
            $this->fallar('medio_pago_id', 'Elige con qué se paga: no puede ser fiado.');
        }

        DB::transaction(function () use ($usuario, $tipo, $data, $persona, $medio, $cobro) {
            // El turno de la bodega: dos abonos a la vez no pagan lo mismo.
            $caja = $this->cajas->tomarTurno($usuario);
            $referencia = $data['referencia_externa'] ?? null;

            if (filled($referencia) && $this->cuentas->yaAbonado($usuario->empresa_id, $referencia)) {
                return;
            }

            $documentos = $this->documentos($tipo, $persona->id, true);
            $saldo = round($documentos->sum('saldo'), 2);
            $monto = round((float) $data['monto'], 2);

            if ($monto > $saldo + 0.001) {
                $this->fallar('monto', 'Solo hay S/ '.number_format($saldo, 2).' por '.($cobro ? 'cobrar.' : 'pagar.'));
            }

            $movimiento = null;
            // Lo cobrado en efectivo entra al cajón; un pago sale de él si se dice.
            $tocaCaja = $medio->tipo === TipoPago::Efectivo && ($cobro || ($data['de_caja'] ?? false));

            if ($tocaCaja && ! $cobro && $caja === null) {
                $this->fallar('de_caja', 'La caja está cerrada: ábrela o indica que el dinero no salió de ella.');
            }

            if ($tocaCaja && $caja !== null) {
                $movimiento = $this->cajas->registrarAutomatico(
                    $usuario,
                    $caja,
                    $cobro ? TipoCaja::Ingreso : TipoCaja::Egreso,
                    $monto,
                    mb_substr(($cobro ? 'Cobro a ' : 'Pago a ').$persona->nombre, 0, 150),
                );
            }

            foreach ($documentos as $documento) {
                if ($monto < 0.001) {
                    break;
                }

                $parte = round(min($monto, $documento['saldo']), 2);
                $monto = round($monto - $parte, 2);

                $this->cuentas->crearAbono([
                    'empresa_id' => $usuario->empresa_id,
                    'tipo' => $tipo,
                    'venta_id' => $cobro ? $documento['id'] : null,
                    'deuda_id' => $cobro ? null : $documento['id'],
                    'monto' => $parte,
                    'medio_pago_id' => $medio->id,
                    'medio_pago_nombre' => $medio->nombre,
                    'medio_pago_tipo' => $medio->tipo,
                    'caja_movimiento_id' => $movimiento?->id,
                    'usuario_id' => $usuario->id,
                    'fecha' => now(),
                    'referencia_externa' => $referencia,
                ]);
            }
        }, 3);
    }

    public function editarAbono(User $usuario, Abono $abono, array $data): void
    {
        $this->exigirPermiso($usuario, $abono->tipo);
        $medio = $this->mediosPago->paraCobrar($usuario, (int) $data['medio_pago_id']);

        if ($medio->tipo === TipoPago::Credito) {
            $this->fallar('medio_pago_id', 'Elige con qué se paga: no puede ser fiado.');
        }

        DB::transaction(function () use ($usuario, $abono, $data, $medio) {
            $turno = $this->cajas->tomarTurno($usuario);
            $referencia = $data['referencia_externa'] ?? null;

            if (filled($referencia) && $this->cuentas->yaAbonado($usuario->empresa_id, $referencia)) {
                return;
            }

            $abono = $this->cuentas->bloquearAbono($abono->id);
            $cobro = $abono->tipo === TipoAbono::Cobro;

            if ($abono->anulado_el !== null) {
                $this->fallar('abono', 'Ese '.($cobro ? 'cobro' : 'pago').' ya se anuló o se cambió.');
            }

            if ($abono->de_anticipo) {
                $this->fallar('abono', 'Ese cobro salió de un anticipo: anúlalo y el dinero vuelve a su favor.');
            }

            $documento = $this->cuentas->documentoDe($abono);
            $monto = round((float) $data['monto'], 2);
            $otros = $documento->abonos()->whereNull('anulado_el')->whereKeyNot($abono->id)->sum('monto');
            $cabe = round(($cobro ? $documento->total : $documento->monto) - $otros, 2);

            if ($monto > $cabe + 0.001) {
                $this->fallar('monto', 'Como mucho S/ '.number_format($cabe, 2).' en este documento.');
            }

            $movimiento = $this->corregirCaja($usuario, $turno, $abono, $medio->tipo, $monto, $data);
            $this->cuentas->anularAbono($abono, $usuario->id);
            $this->cuentas->crearAbono([
                // La fecha es la del pago: esto solo lo corrige.
                ...$abono->only(['empresa_id', 'tipo', 'venta_id', 'deuda_id', 'fecha']),
                'monto' => $monto,
                'medio_pago_id' => $medio->id,
                'medio_pago_nombre' => $medio->nombre,
                'medio_pago_tipo' => $medio->tipo,
                'caja_movimiento_id' => $movimiento,
                'usuario_id' => $usuario->id,
                'referencia_externa' => $referencia,
            ]);
        }, 3);
    }

    /**
     * Pone en la caja la diferencia de un abono que se corrige y devuelve el
     * movimiento que queda ligado a él.
     */
    private function corregirCaja(
        User $usuario,
        ?Caja $turno,
        Abono $abono,
        TipoPago $medio,
        float $monto,
        array $data,
    ): ?int {
        $cobro = $abono->tipo === TipoAbono::Cobro;
        $anterior = $abono->movimientoCaja;
        // Un pago solo toca la caja si el dinero sale de ella.
        $antes = ($cobro ? $abono->medio_pago_tipo === TipoPago::Efectivo : $anterior !== null) ? $abono->monto : 0.0;
        $ahora = $medio === TipoPago::Efectivo && ($cobro || ($data['de_caja'] ?? $anterior !== null))
            ? $monto : 0.0;
        $mover = $this->esDelTurno($turno, $abono) || ($data['mover_caja'] ?? true);

        if (abs($ahora - $antes) < 0.001 || ! $mover) {
            return $ahora > 0 ? $anterior?->id : null;
        }

        if ($turno === null) {
            $this->fallar('caja', 'Abre la caja para registrar la diferencia, o indica que el dinero no se movió.');
        }

        $tipo = $cobro ? TipoCaja::Ingreso : TipoCaja::Egreso;
        $motivo = 'Corrección de un '.($cobro ? 'cobro' : 'pago');
        $nuevo = null;

        $poner = function () use ($usuario, $turno, $tipo, $ahora, $motivo, &$nuevo) {
            if ($ahora > 0) {
                $nuevo = $this->cajas->registrarAutomatico($usuario, $turno, $tipo, $ahora, $motivo)->id;
            }
        };
        $quitar = function () use ($usuario, $turno, $anterior, $tipo, $antes, $motivo) {
            if ($antes <= 0) {
                return;
            }

            if ($anterior?->caja_id === $turno->id) {
                $this->cajas->revertirMovimiento($usuario, $anterior, $antes, $motivo);
            } else {
                $contrario = $tipo === TipoCaja::Ingreso ? TipoCaja::Egreso : TipoCaja::Ingreso;
                $this->cajas->registrarAutomatico($usuario, $turno, $contrario, $antes, $motivo);
            }
        };

        // Primero lo que entra: así la caja no se queda corta a medio camino.
        if ($cobro) {
            $poner();
            $quitar();
        } else {
            $quitar();
            $poner();
        }

        return $nuevo;
    }

    /** Si el abono se anotó en el turno que está abierto. */
    private function esDelTurno(?Caja $turno, Abono $abono): bool
    {
        if ($turno === null) {
            return false;
        }

        return $abono->movimientoCaja !== null
            ? $abono->movimientoCaja->caja_id === $turno->id
            : $abono->fecha->gte($turno->abierta_el);
    }

    private function exigirPermiso(User $usuario, TipoAbono $tipo): void
    {
        $permiso = $tipo === TipoAbono::Cobro ? 'cuentas-por-cobrar.cobrar' : 'cuentas-por-pagar.pagar';
        abort_unless($usuario->puede($permiso), 403, 'No tienes permiso para esta acción.');
    }

    public function anularAbono(User $usuario, Abono $abono): void
    {
        $this->exigirPermiso($usuario, $abono->tipo);

        DB::transaction(function () use ($usuario, $abono) {
            $this->cajas->tomarTurno($usuario);
            $abono = $this->cuentas->bloquearAbono($abono->id);

            if ($abono->anulado_el !== null) {
                return;
            }

            if ($abono->movimientoCaja !== null) {
                $this->cajas->revertirMovimiento(
                    $usuario,
                    $abono->movimientoCaja,
                    $abono->monto,
                    $abono->tipo === TipoAbono::Cobro ? 'Cobro anulado' : 'Pago anulado',
                );
            }

            $this->cuentas->anularAbono($abono, $usuario->id);
        }, 3);
    }

    public function nuevaDeuda(User $usuario, array $data): Deuda
    {
        $proveedor = $this->contactos->exigir(TipoContacto::Proveedor, (int) $data['proveedor_id'], 'proveedor_id');

        return $this->cuentas->crearDeuda([
            'empresa_id' => $usuario->empresa_id,
            'proveedor_id' => $proveedor->id,
            'usuario_id' => $usuario->id,
            'concepto' => trim($data['concepto']),
            'monto' => round((float) $data['monto'], 2),
            'fecha' => now(),
            'vence' => $data['vence'] ?? null,
        ]);
    }

    public function anularDeuda(Deuda $deuda): void
    {
        if ($deuda->compra_id !== null) {
            $this->fallar('deuda', 'Esta deuda viene de una compra: anula la compra.');
        }

        if ($deuda->abonos()->whereNull('anulado_el')->exists()) {
            $this->fallar('deuda', 'Tiene pagos registrados: anúlalos primero.');
        }

        $this->cuentas->anularDeuda($deuda);
    }

    /**
     * Las ventas fiadas o deudas con saldo, en una misma forma.
     *
     * @return Collection<int, array<string, mixed>>
     */
    private function documentos(TipoAbono $tipo, ?int $contactoId = null, bool $bloquear = false): Collection
    {
        return $this->formato($tipo, $tipo === TipoAbono::Cobro
            ? $this->cuentas->fiados($contactoId, $bloquear)
            : $this->cuentas->deudas($contactoId, $bloquear));
    }

    /** @return Collection<int, array<string, mixed>> */
    private function formato(TipoAbono $tipo, EloquentCollection $filas): Collection
    {
        $cobro = $tipo === TipoAbono::Cobro;
        $turno = $filas->isEmpty() ? null : $this->turnos->abierta($filas->first()->empresa_id);

        return collect($filas->all())->map(function (Model $fila) use ($cobro, $turno) {
            /** @var Venta|Deuda $fila */
            $total = $cobro ? $fila->total : $fila->monto;
            $pagado = round($fila->abonos->sum('monto'), 2);

            return [
                'id' => $fila->id,
                'contacto_id' => $cobro ? $fila->cliente_id : $fila->proveedor_id,
                'concepto' => $cobro ? $fila->numeroCompleto() : $fila->concepto,
                'fecha' => $fila->fecha->format('Y-m-d H:i:s'),
                'vence' => $cobro ? null : $fila->vence?->toDateString(),
                // Las que vienen de una compra se anulan con ella.
                'manual' => ! $cobro && $fila->compra_id === null,
                'total' => $total,
                'pagado' => $pagado,
                'saldo' => round($total - $pagado, 2),
                'abonos' => $fila->abonos->map(fn (Abono $a) => [
                    'id' => $a->id,
                    'monto' => $a->monto,
                    'medio' => $a->medio_pago_nombre,
                    'medio_pago_id' => $a->medio_pago_id,
                    'fecha' => $a->fecha->format('Y-m-d H:i:s'),
                    // Para corregirlo: si ese dinero pasó por la caja y si fue
                    // en el turno abierto.
                    'de_anticipo' => (bool) $a->de_anticipo,
                    'en_efectivo' => $cobro
                        ? $a->medio_pago_tipo === TipoPago::Efectivo
                        : $a->caja_movimiento_id !== null,
                    'del_turno' => $this->esDelTurno($turno, $a),
                ])->values()->all(),
            ];
        });
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }
}
