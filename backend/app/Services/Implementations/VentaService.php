<?php

namespace App\Services\Implementations;

use App\Enums\ModoSuelto;
use App\Enums\TipoMovimiento;
use App\Enums\TipoPago;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\CajaRepositoryInterface;
use App\Repositories\Interfaces\VentaRepositoryInterface;
use App\Services\Interfaces\ComprobanteServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\VentaServiceInterface;
use App\Services\Inventario\ErrorInventario;
use App\Services\Inventario\ProcesadorLineas;
use App\Services\Inventario\ReglasInventario;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class VentaService implements VentaServiceInterface
{
    public function __construct(
        private readonly VentaRepositoryInterface $ventas,
        private readonly ProcesadorLineas $procesador,
        private readonly ReglasInventario $reglas,
        private readonly NotificadorInterface $notificador,
        private readonly MedioPagoServiceInterface $mediosPago,
        private readonly CajaRepositoryInterface $cajas,
        private readonly ComprobanteServiceInterface $comprobantes,
    ) {}

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->ventas->paginar($filtros, $porPagina);
    }

    public function resumen(array $filtros): array
    {
        return $this->ventas->resumen($filtros);
    }

    public function detalle(Venta $venta): Venta
    {
        return $this->ventas->cargarDetalle($venta);
    }

    public function cotizar(User $usuario, array $data): array
    {
        $resultados = $this->calcular($usuario, $data['lineas'], false);

        return [
            'lineas' => $resultados,
            'total' => $this->sumar($resultados, 'importe'),
            'ganancia' => $this->sumar($resultados, 'ganancia'),
        ];
    }

    public function registrar(User $usuario, array $data): Venta
    {
        // Si la app reintenta, se devuelve la venta ya cobrada.
        if ($existente = $this->yaRegistrada($usuario, $data)) {
            return $existente;
        }

        // Sin comprobante queda como nota de venta.
        $pedido = $data['comprobante'] ?? null;

        if ($pedido !== null && ! $usuario->puede('comprobantes.emitir')) {
            throw ValidationException::withMessages(['comprobante' => 'No tienes permiso para emitir boletas ni facturas.']);
        }

        try {
            [$venta, $productos, $comprobante] = DB::transaction(function () use ($usuario, $data, $pedido) {
                $resultados = $this->calcular($usuario, $data['lineas'], true);
                $total = $this->sumar($resultados, 'importe');
                // El pago se revisa antes de guardar: si no alcanza, no cambia nada.
                $pago = $this->pago($usuario, $data, $total);
                $productos = $this->procesador->guardarStock($resultados);
                $fecha = now();

                // Toma el turno de la bodega antes de mirar la caja.
                $numero = $this->ventas->siguienteNumero($usuario->empresa_id);

                $venta = $this->ventas->crear([
                    ...$pago,
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    // Con la caja cerrada se vende igual, sin turno.
                    'caja_id' => $this->cajas->abierta($usuario->empresa_id, true)?->id,
                    'numero' => $numero,
                    'fecha' => $fecha,
                    'total' => $total,
                    'ganancia' => $this->sumar($resultados, 'ganancia'),
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                ], $this->procesador->movimientos($resultados, [
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'tipo' => TipoMovimiento::Venta,
                    'fecha' => $fecha,
                ]));

                // Si no se puede emitir, la venta tampoco se guarda.
                $comprobante = $pedido === null ? null
                    : $this->comprobantes->registrarDeVenta($usuario, $venta, $pedido);

                return [$venta, $productos, $comprobante];
            }, 3);
        } catch (UniqueConstraintViolationException $e) {
            // Dos reintentos a la vez con la misma referencia: gana el primero.
            return $this->yaRegistrada($usuario, $data) ?? throw $e;
        }

        $this->notificador->stockActualizado($usuario->empresa_id, $productos);

        // SUNAT se llama con todo guardado, sin mantener bloqueos abiertos.
        if ($comprobante !== null) {
            $this->comprobantes->intentarEnvio($comprobante);
        }

        return $this->detalle($venta);
    }

    /** @return array<int, ResultadoLinea> */
    private function calcular(User $usuario, array $lineas, bool $bloquear): array
    {
        return $this->procesador->procesar(
            $lineas,
            fn (array $linea, Producto $producto, ?Presentacion $presentacion) => $presentacion === null
                ? $this->reglas->venderSuelto(
                    $producto,
                    ModoSuelto::from($linea['suelto']['modo']),
                    (float) $linea['suelto']['valor'],
                    (bool) ($linea['suelto']['redondear'] ?? true),
                )
                : $this->reglas->vender(
                    $producto,
                    $presentacion,
                    (float) $linea['cantidad'],
                    $this->precio($usuario, $presentacion, $linea['precio'] ?? null),
                ),
            $bloquear,
        );
    }

    /** Cobrar otro precio que el de la presentación necesita permiso. */
    private function precio(User $usuario, Presentacion $presentacion, mixed $pedido): ?float
    {
        if ($pedido === null) {
            return null;
        }

        if (abs((float) $pedido - $presentacion->precio_venta) > 0.001 && ! $usuario->puede('ventas.rebajar')) {
            throw new ErrorInventario('No tienes permiso para cambiar el precio.');
        }

        return (float) $pedido;
    }

    /**
     * Revisa que el pago cubra el total y arma lo que se guarda de él.
     *
     * @return array<string, mixed>
     */
    private function pago(User $usuario, array $data, float $total): array
    {
        $medio = $this->mediosPago->paraCobrar($usuario, (int) $data['medio_pago_id']);
        $recibido = null;
        $cliente = null;

        if ($medio->tipo === TipoPago::Efectivo) {
            $recibido = round((float) ($data['recibido'] ?? 0), 2);

            if ($recibido < $total - 0.001) {
                throw ValidationException::withMessages([
                    'recibido' => 'Faltan S/ '.number_format($total - $recibido, 2).'.',
                ]);
            }
        }

        if ($medio->tipo === TipoPago::Credito) {
            // En una factura fiada basta con la razón social.
            $cliente = trim((string) ($data['cliente'] ?? $data['comprobante']['cliente']['nombre'] ?? ''));

            if ($cliente === '') {
                throw ValidationException::withMessages(['cliente' => 'Escribe quién se lleva fiado.']);
            }
        }

        return [
            'medio_pago_id' => $medio->id,
            'medio_pago_nombre' => $medio->nombre,
            'medio_pago_tipo' => $medio->tipo,
            'recibido' => $recibido,
            'vuelto' => $recibido === null ? 0.0 : round($recibido - $total, 2),
            'cliente' => $cliente,
        ];
    }

    /** @param array<int, ResultadoLinea> $resultados */
    private function sumar(array $resultados, string $campo): float
    {
        return round(array_sum(array_map(fn (ResultadoLinea $r) => (float) $r->{$campo}, $resultados)), 2);
    }

    private function yaRegistrada(User $usuario, array $data): ?Venta
    {
        if (blank($data['referencia_externa'] ?? null)) {
            return null;
        }

        $existente = $this->ventas->porReferencia($usuario->empresa_id, $data['referencia_externa']);

        return $existente ? $this->detalle($existente) : null;
    }
}
