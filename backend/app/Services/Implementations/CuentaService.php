<?php

namespace App\Services\Implementations;

use App\Enums\TipoAbono;
use App\Enums\TipoCaja;
use App\Enums\TipoContacto;
use App\Enums\TipoPago;
use App\Models\Abono;
use App\Models\Contacto;
use App\Models\Deuda;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\CuentaServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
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
    ) {}

    public function pendientes(TipoAbono $tipo): array
    {
        $documentos = $this->documentos($tipo);
        $personas = Contacto::whereKey($documentos->pluck('contacto_id')->filter()->unique())->get()->keyBy('id');

        $cuentas = $documentos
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
            })
            // Primero quien más debe.
            ->sortByDesc('saldo')
            ->values()
            ->all();

        return ['total' => round($documentos->sum('saldo'), 2), 'cuentas' => $cuentas];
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

    public function anularAbono(User $usuario, Abono $abono): void
    {
        $permiso = $abono->tipo === TipoAbono::Cobro ? 'cuentas-por-cobrar.cobrar' : 'cuentas-por-pagar.pagar';
        abort_unless($usuario->puede($permiso), 403, 'No tienes permiso para esta acción.');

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
        $cobro = $tipo === TipoAbono::Cobro;
        $filas = $cobro
            ? $this->cuentas->fiados($contactoId, $bloquear)
            : $this->cuentas->deudas($contactoId, $bloquear);

        return collect($filas->all())->map(function (Model $fila) use ($cobro) {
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
                    'fecha' => $a->fecha->format('Y-m-d H:i:s'),
                ])->values()->all(),
            ];
        });
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }
}
