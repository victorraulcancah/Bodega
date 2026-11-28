<?php

namespace App\Services\Implementations;

use App\Enums\TipoAbono;
use App\Models\User;
use App\Repositories\Interfaces\ReporteRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\CuentaServiceInterface;
use App\Services\Interfaces\ReporteServiceInterface;

class ReporteService implements ReporteServiceInterface
{
    public function __construct(
        private readonly ReporteRepositoryInterface $reportes,
        private readonly CuentaServiceInterface $cuentas,
        private readonly CajaServiceInterface $cajas,
    ) {}

    public function ganancias(string $desde, string $hasta): array
    {
        $totales = $this->reportes->ventas($desde, $hasta);

        return [
            'desde' => $desde,
            'hasta' => $hasta,
            ...$totales,
            'costo' => round($totales['total'] - $totales['ganancia'], 2),
            'por_dia' => $this->reportes->ventasPorDia($desde, $hasta),
            'por_producto' => $this->reportes->ventasPorProducto($desde, $hasta, 'ganancia', 50),
        ];
    }

    public function resumen(User $usuario): array
    {
        $hoy = today()->toDateString();
        $haceSeisDias = today()->subDays(6)->toDateString();
        $verVentas = $usuario->puede('ventas.ver');
        $ventas = $this->reportes->ventas($hoy, $hoy);
        $caja = $usuario->puede('caja.ver') ? $this->cajas->actual($usuario) : null;

        return [
            'ventas_hoy' => $verVentas ? $ventas['total'] : null,
            'cantidad_ventas_hoy' => $verVentas ? $ventas['cantidad'] : null,
            'ganancia_hoy' => $usuario->puede('ganancias.ver') ? $ventas['ganancia'] : null,
            'compras_hoy' => $usuario->puede('compras.ver') ? $this->reportes->compras($hoy, $hoy) : null,
            // null también con la caja cerrada.
            'en_caja' => $caja?->esperado,
            'por_cobrar' => $usuario->puede('cuentas-por-cobrar.ver')
                ? $this->cuentas->pendientes(TipoAbono::Cobro)['total']
                : null,
            'por_pagar' => $usuario->puede('cuentas-por-pagar.ver')
                ? $this->cuentas->pendientes(TipoAbono::Pago)['total']
                : null,
            'semana' => $verVentas ? $this->semana($haceSeisDias, $hoy) : null,
            'mas_vendidos' => $verVentas ? $this->masVendidos($haceSeisDias, $hoy) : null,
        ];
    }

    /** Los siete días, también los que no vendieron. */
    private function semana(string $desde, string $hasta): array
    {
        $conVentas = collect($this->reportes->ventasPorDia($desde, $hasta))->keyBy('fecha');

        return collect(range(6, 0))
            ->map(fn (int $atras) => today()->subDays($atras)->toDateString())
            ->map(fn (string $fecha) => ['fecha' => $fecha, 'total' => $conVentas->get($fecha)['total'] ?? 0.0])
            ->all();
    }

    private function masVendidos(string $desde, string $hasta): array
    {
        return array_map(
            fn (array $p) => [
                'producto' => $p['producto'],
                'unidad_base' => $p['unidad_base'],
                'unidades' => $p['unidades'],
                'importe' => $p['importe'],
            ],
            $this->reportes->ventasPorProducto($desde, $hasta, 'importe', 5),
        );
    }
}
