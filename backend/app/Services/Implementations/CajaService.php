<?php

namespace App\Services\Implementations;

use App\Enums\TipoCaja;
use App\Enums\TipoPago;
use App\Models\Caja;
use App\Models\CajaMovimiento;
use App\Models\User;
use App\Models\Venta;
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
                if ($tipo === TipoCaja::Egreso) {
                    $this->exigirEfectivo($caja, $monto);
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
                'cobros_cierre' => $this->cajas->cobros($caja),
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
        // Un turno cerrado muestra lo que tenía al cerrarse.
        $cobros = $caja->cobros_cierre ?? $this->cajas->cobros($caja);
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

    public function anularMovimiento(User $usuario, CajaMovimiento $movimiento): EstadoCaja
    {
        $caja = DB::transaction(function () use ($usuario, $movimiento) {
            $caja = $this->tomarAbierta($usuario, $movimiento->caja_id);
            $movimiento->refresh();

            if ($movimiento->automatico) {
                $this->fallar('movimiento', 'Lo anotó el sistema: anula la venta o el pago que lo generó.');
            }

            if ($movimiento->anulado_el === null) {
                $this->quitar($usuario, $caja, $movimiento);
            }

            return $caja;
        }, 3);

        return $this->estado($caja);
    }

    public function tomarTurno(User $usuario): ?Caja
    {
        $this->cajas->reservar($usuario->empresa_id);

        return $this->cajas->abierta($usuario->empresa_id, true);
    }

    public function registrarAutomatico(User $usuario, Caja $caja, TipoCaja $tipo, float $monto, string $motivo): CajaMovimiento
    {
        if ($tipo === TipoCaja::Egreso) {
            $this->exigirEfectivo($caja, $monto);
        }

        return $this->cajas->agregarMovimiento($caja, [
            'empresa_id' => $usuario->empresa_id,
            'usuario_id' => $usuario->id,
            'tipo' => $tipo,
            'monto' => $monto,
            'motivo' => $motivo,
            'fecha' => now(),
            'automatico' => true,
        ]);
    }

    public function revertirMovimiento(User $usuario, CajaMovimiento $movimiento, float $monto, string $motivo): void
    {
        $caja = $this->tomarTurno($usuario)
            ?? $this->fallar('caja', 'Abre la caja para mover ese efectivo.');

        // Si es entero y de este turno basta con anularlo.
        if ($movimiento->caja_id === $caja->id && abs($movimiento->monto - $monto) < 0.001
            && $movimiento->anulado_el === null) {
            $this->quitar($usuario, $caja, $movimiento);

            return;
        }

        $contrario = $movimiento->tipo === TipoCaja::Ingreso ? TipoCaja::Egreso : TipoCaja::Ingreso;
        $this->registrarAutomatico($usuario, $caja, $contrario, $monto, $motivo);
    }

    public function devolverVenta(User $usuario, Venta $venta): array
    {
        $caja = $this->tomarTurno($usuario);
        $efectivo = $venta->medio_pago_tipo === TipoPago::Efectivo;

        // Del turno abierto: simplemente deja de contar.
        if ($caja !== null && $venta->caja_id === $caja->id) {
            if ($efectivo) {
                $this->exigirEfectivo($caja, $venta->total);
            }

            return ['caja_id' => null];
        }

        if (! $efectivo) {
            return [];
        }

        // Un turno cerrado no se toca: el dinero sale de la caja de ahora.
        if ($caja !== null) {
            $this->registrarAutomatico($usuario, $caja, TipoCaja::Egreso, $venta->total, "Devolución {$venta->numeroCompleto()}");
        } elseif ($venta->caja_id !== null) {
            $this->fallar('caja', 'Abre la caja para registrar la devolución del efectivo.');
        }

        return [];
    }

    public function esDelTurno(User $usuario, Venta $venta): bool
    {
        $caja = $this->cajas->abierta($usuario->empresa_id);

        return $caja !== null && $venta->caja_id === $caja->id;
    }

    public function corregirVenta(User $usuario, Venta $venta, float $efectivo, bool $mover): void
    {
        $caja = $this->tomarTurno($usuario);
        $antes = $venta->medio_pago_tipo === TipoPago::Efectivo ? $venta->total : 0.0;
        $diferencia = round($efectivo - $antes, 2);

        // La del turno abierto se cuenta desde la venta: basta con cambiarla.
        if ($caja !== null && $venta->caja_id === $caja->id) {
            if ($diferencia < 0) {
                $this->exigirEfectivo($caja, -$diferencia);
            }

            return;
        }

        $this->conservarCierre($venta->caja_id);

        if (! $mover || abs($diferencia) < 0.001) {
            return;
        }

        if ($caja === null) {
            $this->fallar('caja', 'Abre la caja para registrar la diferencia, o indica que el dinero no se movió.');
        }

        $this->registrarAutomatico(
            $usuario,
            $caja,
            $diferencia > 0 ? TipoCaja::Ingreso : TipoCaja::Egreso,
            abs($diferencia),
            "Corrección {$venta->numeroCompleto()}",
        );
    }

    /** Los turnos cerrados antes de que se guardara su resumen lo guardan ahora. */
    private function conservarCierre(?int $cajaId): void
    {
        $caja = $cajaId === null ? null : $this->cajas->bloquear($cajaId);

        if ($caja !== null && $caja->cobros_cierre === null) {
            $this->cajas->actualizar($caja, ['cobros_cierre' => $this->cajas->cobros($caja)]);
        }
    }

    private function quitar(User $usuario, Caja $caja, CajaMovimiento $movimiento): void
    {
        if ($movimiento->tipo === TipoCaja::Ingreso) {
            $this->exigirEfectivo($caja, $movimiento->monto);
        }

        $movimiento->update(['anulado_el' => now(), 'anulado_por' => $usuario->id]);
    }

    /** Que en el cajón haya al menos ese efectivo. */
    private function exigirEfectivo(Caja $caja, float $monto): void
    {
        $disponible = $this->estado($caja)->esperado;

        if ($monto > $disponible + 0.001) {
            $this->fallar('monto', 'No hay tanto efectivo: en caja hay S/ '.number_format($disponible, 2).'.');
        }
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
