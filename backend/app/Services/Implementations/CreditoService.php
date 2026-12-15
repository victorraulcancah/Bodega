<?php

namespace App\Services\Implementations;

use App\Enums\TipoAbono;
use App\Enums\TipoCaja;
use App\Enums\TipoContacto;
use App\Enums\TipoPago;
use App\Models\Abono;
use App\Models\Contacto;
use App\Models\MedioPago;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\CreditoServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CreditoService implements CreditoServiceInterface
{
    public function __construct(
        private readonly CuentaRepositoryInterface $cuentas,
        private readonly ContactoServiceInterface $contactos,
        private readonly MedioPagoServiceInterface $mediosPago,
        private readonly CajaServiceInterface $cajas,
    ) {}

    public function aplicar(User $usuario, int $clienteId): void
    {
        $resta = $this->cuentas->aFavor($clienteId, true);

        if ($resta < 0.001) {
            return;
        }

        // Primero lo más viejo.
        foreach ($this->cuentas->fiados($clienteId, true) as $venta) {
            $parte = round(min($resta, $venta->total - $venta->abonos->sum('monto')), 2);

            if ($parte <= 0) {
                continue;
            }

            $this->cuentas->crearAbono([
                'empresa_id' => $usuario->empresa_id,
                'tipo' => TipoAbono::Cobro,
                'venta_id' => $venta->id,
                'monto' => $parte,
                'medio_pago_nombre' => 'Anticipo',
                // No entra a la caja: ese dinero entró cuando lo dejó.
                'medio_pago_tipo' => TipoPago::Digital,
                'de_anticipo' => true,
                'usuario_id' => $usuario->id,
                'fecha' => now(),
            ]);

            $resta = round($resta - $parte, 2);

            if ($resta < 0.001) {
                break;
            }
        }
    }

    public function liberar(User $usuario, Venta $venta): void
    {
        foreach ($venta->abonos()->where('de_anticipo', true)->get() as $abono) {
            $this->cuentas->anularAbono($abono, $usuario->id);
        }
    }

    public function exigirLinea(int $clienteId): void
    {
        $cliente = $this->contactos->exigir(TipoContacto::Cliente, $clienteId, 'cliente_id');

        if ($cliente->limite_credito === null) {
            return;
        }

        $neto = round($this->deuda($clienteId, true) - $this->cuentas->aFavor($clienteId, true), 2);

        if ($neto > $cliente->limite_credito + 0.001) {
            $this->fallar('cliente', "{$cliente->nombre} pasaría su línea de crédito de S/ "
                .number_format($cliente->limite_credito, 2).': quedaría debiendo S/ '.number_format($neto, 2).'.');
        }
    }

    public function fijarLinea(Contacto $cliente, ?float $limite): void
    {
        $this->contactos->actualizar($cliente, ['limite_credito' => $limite === null ? null : round($limite, 2)]);
    }

    public function anticipar(User $usuario, Contacto $cliente, array $data): void
    {
        $medio = $this->medio($usuario, $data);

        DB::transaction(function () use ($usuario, $cliente, $data, $medio) {
            $caja = $this->cajas->tomarTurno($usuario);

            if ($this->repetido($usuario, $data)) {
                return;
            }

            $monto = round((float) $data['monto'], 2);
            $movimiento = null;

            if ($medio->tipo === TipoPago::Efectivo && $caja !== null) {
                $movimiento = $this->cajas->registrarAutomatico(
                    $usuario, $caja, TipoCaja::Ingreso, $monto, mb_substr("Anticipo de {$cliente->nombre}", 0, 150),
                );
            }

            $this->anotar($usuario, $cliente, $medio, $monto, $movimiento?->id, $data);
            $this->aplicar($usuario, $cliente->id);
        }, 3);
    }

    public function devolver(User $usuario, Contacto $cliente, array $data): void
    {
        $medio = $this->medio($usuario, $data);

        DB::transaction(function () use ($usuario, $cliente, $data, $medio) {
            $caja = $this->cajas->tomarTurno($usuario);

            if ($this->repetido($usuario, $data)) {
                return;
            }

            $monto = round((float) $data['monto'], 2);
            $aFavor = $this->cuentas->aFavor($cliente->id, true);

            if ($monto > $aFavor + 0.001) {
                $this->fallar('monto', 'Solo tiene S/ '.number_format(max($aFavor, 0), 2).' a favor.');
            }

            $movimiento = null;

            if ($medio->tipo === TipoPago::Efectivo && ($data['de_caja'] ?? true)) {
                if ($caja === null) {
                    $this->fallar('de_caja', 'La caja está cerrada: ábrela o indica que el dinero no salió de ella.');
                }

                $movimiento = $this->cajas->registrarAutomatico(
                    $usuario, $caja, TipoCaja::Egreso, $monto, mb_substr("Devolución a {$cliente->nombre}", 0, 150),
                );
            }

            $this->anotar($usuario, $cliente, $medio, -$monto, $movimiento?->id, $data);
        }, 3);
    }

    public function estado(Contacto $cliente): array
    {
        $movimientos = collect();
        $poner = fn (string $fecha, int $orden, string $concepto, float $cargo, float $abono) => $movimientos->push(
            compact('fecha', 'orden', 'concepto', 'cargo', 'abono'),
        );

        foreach ($this->cuentas->fiadoDe($cliente->id) as $venta) {
            $numero = $venta->numeroCompleto();
            $poner($venta->fecha->format('Y-m-d H:i:s'), 0, "Fiado {$numero}", $venta->total, 0.0);

            // Lo que salió de un anticipo ya está anotado cuando lo dejó.
            foreach ($venta->abonos->where('de_anticipo', false) as $abono) {
                /** @var Abono $abono */
                $poner($abono->fecha->format('Y-m-d H:i:s'), 1, "Cobro {$numero} ({$abono->medio_pago_nombre})", 0.0, $abono->monto);
            }
        }

        foreach ($this->cuentas->anticiposDe($cliente->id) as $anticipo) {
            $entrega = $anticipo->monto > 0;
            $poner(
                $anticipo->fecha->format('Y-m-d H:i:s'),
                1,
                ($entrega ? 'Anticipo' : 'Devolución')." ({$anticipo->medio_pago_nombre})",
                $entrega ? 0.0 : -$anticipo->monto,
                $entrega ? $anticipo->monto : 0.0,
            );
        }

        $saldo = 0.0;
        $filas = $movimientos->sortBy([['fecha', 'asc'], ['orden', 'asc']])->values()->map(
            function (array $m) use (&$saldo) {
                $saldo = round($saldo + $m['cargo'] - $m['abono'], 2);
                unset($m['orden']);

                return [...$m, 'saldo' => $saldo];
            },
        );

        $deuda = $this->deuda($cliente->id);
        $aFavor = max($this->cuentas->aFavor($cliente->id), 0.0);
        $limite = $cliente->limite_credito;

        return [
            'cliente' => [
                'id' => $cliente->id,
                'nombre' => $cliente->nombre,
                'documento' => $cliente->documento,
                'telefono' => $cliente->telefono,
                'limite_credito' => $limite,
            ],
            'deuda' => $deuda,
            'a_favor' => $aFavor,
            // Cuánto más se le puede fiar; nulo si no tiene tope.
            'disponible' => $limite === null ? null : max(round($limite - $deuda + $aFavor, 2), 0.0),
            'movimientos' => $filas->all(),
        ];
    }

    private function deuda(int $clienteId, bool $bloquear = false): float
    {
        return round($this->cuentas->fiados($clienteId, $bloquear)
            ->sum(fn (Venta $v) => $v->total - $v->abonos->sum('monto')), 2);
    }

    private function medio(User $usuario, array $data): MedioPago
    {
        $medio = $this->mediosPago->paraCobrar($usuario, (int) $data['medio_pago_id']);

        if ($medio->tipo === TipoPago::Credito) {
            $this->fallar('medio_pago_id', 'Elige con qué se paga: no puede ser fiado.');
        }

        return $medio;
    }

    private function repetido(User $usuario, array $data): bool
    {
        $referencia = $data['referencia_externa'] ?? null;

        return filled($referencia) && $this->cuentas->yaAnticipado($usuario->empresa_id, $referencia);
    }

    private function anotar(User $usuario, Contacto $cliente, MedioPago $medio, float $monto, ?int $movimiento, array $data): void
    {
        $this->cuentas->crearAnticipo([
            'empresa_id' => $usuario->empresa_id,
            'cliente_id' => $cliente->id,
            'monto' => $monto,
            'medio_pago_id' => $medio->id,
            'medio_pago_nombre' => $medio->nombre,
            'medio_pago_tipo' => $medio->tipo,
            'caja_movimiento_id' => $movimiento,
            'usuario_id' => $usuario->id,
            'fecha' => now(),
            'referencia_externa' => $data['referencia_externa'] ?? null,
        ]);
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }
}
