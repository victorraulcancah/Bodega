<?php

namespace App\Services\Implementations;

use App\Enums\TipoCaja;
use App\Enums\TipoPago;
use App\Models\Caja;
use App\Models\User;
use App\Repositories\Interfaces\CajaRepositoryInterface;
use App\Services\Caja\EstadoCaja;
use App\Services\Interfaces\CajaServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CajaService implements CajaServiceInterface
{
    public function __construct(
        private readonly CajaRepositoryInterface $cajas,
    ) {}

    public function actual(User $usuario): ?EstadoCaja
    {
        $caja = $this->cajas->abierta($usuario->empresa_id);

        return $caja ? $this->estado($caja) : null;
    }

    public function abrir(User $usuario, array $data): EstadoCaja
    {
        $caja = DB::transaction(function () use ($usuario, $data) {
            $this->cajas->reservar($usuario->empresa_id);

            if ($this->cajas->abierta($usuario->empresa_id, true) !== null) {
                $this->fallar('caja', 'La caja ya está abierta.');
            }

            return $this->cajas->crear([
                'empresa_id' => $usuario->empresa_id,
                'abierta' => true,
                'monto_apertura' => round((float) $data['monto_apertura'], 2),
                'abierta_por' => $usuario->id,
                'abierta_el' => now(),
            ]);
        }, 3);

        return $this->estado($caja);
    }

    public function mover(User $usuario, array $data): EstadoCaja
    {
        // Si la app reintenta, no se anota dos veces.
        if ($anterior = $this->yaAnotado($usuario, $data)) {
            return $anterior;
        }

        try {
            $caja = DB::transaction(function () use ($usuario, $data) {
                $caja = $this->tomarAbierta($usuario, (int) $data['caja_id']);
                $tipo = TipoCaja::from($data['tipo']);
                $monto = round((float) $data['monto'], 2);
                $disponible = $this->estado($caja)->esperado;

                if ($tipo === TipoCaja::Egreso && $monto > $disponible + 0.001) {
                    $this->fallar('monto', 'No hay tanto efectivo: en caja hay S/ '.number_format($disponible, 2).'.');
                }

                $this->cajas->agregarMovimiento($caja, [
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'tipo' => $tipo,
                    'monto' => $monto,
                    'motivo' => trim($data['motivo']),
                    'fecha' => now(),
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                ]);

                return $caja;
            }, 3);
        } catch (UniqueConstraintViolationException $e) {
            return $this->yaAnotado($usuario, $data) ?? throw $e;
        }

        return $this->estado($caja);
    }

    public function cerrar(User $usuario, array $data): EstadoCaja
    {
        $caja = DB::transaction(function () use ($usuario, $data) {
            $caja = $this->tomarAbierta($usuario, (int) $data['caja_id']);
            $esperado = $this->estado($caja)->esperado;
            $contado = round((float) $data['monto_contado'], 2);

            return $this->cajas->actualizar($caja, [
                'abierta' => null,
                'cerrada_por' => $usuario->id,
                'cerrada_el' => now(),
                'monto_esperado' => $esperado,
                'monto_contado' => $contado,
                // Positiva sobra, negativa falta.
                'diferencia' => round($contado - $esperado, 2),
                'observacion' => $data['observacion'] ?? null,
            ]);
        }, 3);

        return $this->estado($caja);
    }

    public function historial(int $porPagina): LengthAwarePaginator
    {
        return $this->cajas->cerradas($porPagina);
    }

    public function estado(Caja $caja): EstadoCaja
    {
        $cobros = $this->cajas->cobros($caja);
        $movimientos = $this->cajas->totalMovimientos($caja);
        // Solo el efectivo está en el cajón.
        $efectivo = array_sum(array_map(
            fn (array $c) => $c['tipo'] === TipoPago::Efectivo->value ? $c['total'] : 0,
            $cobros,
        ));

        return new EstadoCaja(
            caja: $this->cajas->cargarDetalle($caja),
            cobros: $cobros,
            ingresos: $movimientos['ingreso'],
            egresos: $movimientos['egreso'],
            esperado: round($caja->monto_apertura + $efectivo + $movimientos['ingreso'] - $movimientos['egreso'], 2),
        );
    }

    /** La caja abierta, siempre que sea la que la app cree que está abierta. */
    private function tomarAbierta(User $usuario, int $id): Caja
    {
        $this->cajas->reservar($usuario->empresa_id);
        $caja = $this->cajas->abierta($usuario->empresa_id, true);

        if ($caja === null || $caja->id !== $id) {
            $this->fallar('caja', 'Esa caja ya se cerró. Actualiza para ver cómo está.');
        }

        return $caja;
    }

    private function yaAnotado(User $usuario, array $data): ?EstadoCaja
    {
        if (blank($data['referencia_externa'] ?? null)) {
            return null;
        }

        $movimiento = $this->cajas->movimientoPorReferencia($usuario->empresa_id, $data['referencia_externa']);

        return $movimiento ? $this->estado($movimiento->caja) : null;
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }
}
