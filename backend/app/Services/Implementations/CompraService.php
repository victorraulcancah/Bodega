<?php

namespace App\Services\Implementations;

use App\Enums\TipoCaja;
use App\Enums\TipoContacto;
use App\Enums\TipoMovimiento;
use App\Enums\TipoPago;
use App\Models\Compra;
use App\Models\Movimiento;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use App\Repositories\Interfaces\CompraRepositoryInterface;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\CompraServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Inventario\ErrorInventario;
use App\Services\Inventario\ProcesadorLineas;
use App\Services\Inventario\ReglasInventario;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CompraService implements CompraServiceInterface
{
    public function __construct(
        private readonly CompraRepositoryInterface $compras,
        private readonly ProcesadorLineas $procesador,
        private readonly ReglasInventario $reglas,
        private readonly NotificadorInterface $notificador,
        private readonly ContactoServiceInterface $contactos,
        private readonly CuentaRepositoryInterface $cuentas,
        private readonly ProductoRepositoryInterface $productos,
        private readonly MedioPagoServiceInterface $mediosPago,
        private readonly CajaServiceInterface $cajas,
    ) {}

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->compras->paginar($filtros, $porPagina);
    }

    public function detalle(Compra $compra): Compra
    {
        return $this->compras->cargarDetalle($compra);
    }

    public function cotizar(array $data): array
    {
        $resultados = $this->calcular($data['lineas'], false);

        return ['lineas' => $resultados, 'total' => $this->total($resultados)];
    }

    public function registrar(User $usuario, array $data): Compra
    {
        // Si la app reintenta, se devuelve la compra ya guardada.
        if ($existente = $this->yaRegistrada($usuario, $data)) {
            return $existente;
        }

        $proveedor = isset($data['proveedor_id'])
            ? $this->contactos->exigir(TipoContacto::Proveedor, (int) $data['proveedor_id'], 'proveedor_id')
            : null;
        $credito = (bool) ($data['credito'] ?? false);

        if ($credito && $proveedor === null) {
            throw ValidationException::withMessages(['proveedor_id' => 'Para comprar al crédito elige el proveedor.']);
        }

        $porRecibir = (bool) ($data['por_recibir'] ?? false);
        $medio = ! $credito && isset($data['medio_pago_id'])
            ? $this->mediosPago->paraCobrar($usuario, (int) $data['medio_pago_id'])
            : null;

        if ($medio?->tipo === TipoPago::Credito) {
            throw ValidationException::withMessages(['medio_pago_id' => 'Elige con qué pagaste. Si la debes, ponla al crédito.']);
        }

        try {
            [$compra, $productos] = DB::transaction(function () use ($usuario, $data, $proveedor, $credito, $porRecibir, $medio) {
                // El turno se toma antes que los productos, igual que al vender.
                $caja = null;
                if ($medio?->tipo === TipoPago::Efectivo && ($data['de_caja'] ?? false)) {
                    $caja = $this->cajas->tomarTurno($usuario) ?? throw ValidationException::withMessages([
                        'de_caja' => 'La caja está cerrada: ábrela o indica que el dinero no salió de ella.',
                    ]);
                }

                $resultados = $this->calcular($data['lineas'], ! $porRecibir);
                $productos = $porRecibir ? [] : $this->procesador->guardarStock($resultados);
                $fecha = now();
                $salida = $caja === null ? null : $this->cajas->registrarAutomatico(
                    $usuario,
                    $caja,
                    TipoCaja::Egreso,
                    $this->total($resultados),
                    mb_substr($proveedor ? "Compra a {$proveedor->nombre}" : 'Compra de mercadería', 0, 150),
                );

                $compra = $this->compras->crear([
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'proveedor_id' => $proveedor?->id,
                    'fecha' => $fecha,
                    'total' => $this->total($resultados),
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                    'medio_pago_id' => $medio?->id,
                    'medio_pago_nombre' => $medio?->nombre,
                    'medio_pago_tipo' => $medio?->tipo,
                    'caja_movimiento_id' => $salida?->id,
                    'por_recibir' => $porRecibir ? $this->loQueFalta($data['lineas'], $resultados) : null,
                    'recibida_el' => $porRecibir ? null : $fecha,
                ], $porRecibir ? [] : $this->movimientos($usuario, $resultados));

                // Al crédito queda por pagar.
                if ($credito) {
                    $this->cuentas->crearDeuda([
                        'empresa_id' => $usuario->empresa_id,
                        'proveedor_id' => $proveedor->id,
                        'compra_id' => $compra->id,
                        'usuario_id' => $usuario->id,
                        'concepto' => "Compra del {$fecha->format('d/m/Y')}",
                        'monto' => $compra->total,
                        'fecha' => $fecha,
                        'vence' => $data['vence'] ?? null,
                    ]);
                }

                return [$compra, $productos];
            }, 3);
        } catch (UniqueConstraintViolationException $e) {
            // Dos reintentos a la vez con la misma referencia: gana el primero.
            return $this->yaRegistrada($usuario, $data) ?? throw $e;
        }

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra);
    }

    public function recibir(User $usuario, Compra $compra): Compra
    {
        $productos = DB::transaction(function () use ($usuario, $compra) {
            $compra = $this->compras->bloquear($compra);

            if ($compra->anulada_el !== null) {
                throw ValidationException::withMessages(['compra' => 'Esa compra está anulada.']);
            }

            if ($compra->por_recibir === null) {
                return [];
            }

            $resultados = $this->calcular($compra->por_recibir, true);
            $productos = $this->procesador->guardarStock($resultados);

            $this->compras->agregarLineas($compra, $this->movimientos($usuario, $resultados));
            $this->compras->actualizar($compra, ['por_recibir' => null, 'recibida_el' => now()]);

            return $productos;
        }, 3);

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra->refresh());
    }

    public function anular(User $usuario, Compra $compra, string $motivo): Compra
    {
        $productos = DB::transaction(function () use ($usuario, $compra, $motivo) {
            $compra = $this->compras->bloquear($compra);

            if ($compra->anulada_el !== null) {
                return [];
            }

            $deuda = $compra->deuda;

            if ($deuda?->abonos()->whereNull('anulado_el')->exists()) {
                throw ValidationException::withMessages([
                    'compra' => 'Tiene pagos registrados: anúlalos primero en Cuentas por pagar.',
                ]);
            }

            // Lo pagado con efectivo de la caja vuelve a ella.
            if ($compra->movimientoCaja !== null) {
                $this->cajas->revertirMovimiento($usuario, $compra->movimientoCaja, $compra->total, 'Compra anulada');
            }

            $lineas = $compra->lineas()->get();
            $productos = $this->productos->porIds($lineas->pluck('producto_id')->unique()->all(), true);

            $filas = $lineas->map(function (Movimiento $linea) use ($usuario, $productos, $motivo) {
                $producto = $productos->get($linea->producto_id);

                try {
                    $this->reglas->retirar($producto, $linea->unidades_base, $linea->importe);
                } catch (ErrorInventario $e) {
                    throw ValidationException::withMessages(['compra' => "{$producto->nombre}: {$e->getMessage()}"]);
                }

                return [
                    ...$linea->only([
                        'empresa_id', 'producto_id', 'compra_id', 'producto_nombre', 'presentacion_nombre',
                        'codigo_sunat', 'tipo_igv', 'cantidad', 'unidades_base', 'importe', 'suelto',
                    ]),
                    'usuario_id' => $usuario->id,
                    'tipo' => TipoMovimiento::AnulacionCompra,
                    'fecha' => now(),
                    'stock_resultante' => $producto->stock,
                    'motivo' => $motivo,
                ];
            });

            foreach ($productos as $producto) {
                $this->productos->guardar($producto);
            }

            $this->productos->anotarMovimientos($filas->all());

            if ($deuda !== null) {
                $this->cuentas->anularDeuda($deuda);
            }

            $this->compras->actualizar($compra, [
                'anulada_el' => now(),
                'anulada_por' => $usuario->id,
                'motivo_anulacion' => $motivo,
            ]);

            return $productos->values()->all();
        }, 3);

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra->refresh());
    }

    /**
     * Las líneas de una compra que todavía no llega, como se guardan hasta recibirla.
     *
     * @param  array<int, array<string, mixed>>  $lineas
     * @param  array<int, ResultadoLinea>  $resultados  en el orden de las líneas
     * @return array<int, array<string, mixed>>
     */
    private function loQueFalta(array $lineas, array $resultados): array
    {
        ksort($lineas);

        return array_map(fn (array $linea, ResultadoLinea $r) => [
            'presentacion_id' => (int) $linea['presentacion_id'],
            'cantidad' => $r->cantidad,
            'costo_total' => $r->importe,
            'producto' => $r->producto->nombre,
            'presentacion' => $r->presentacion,
        ], array_values($lineas), $resultados);
    }

    /**
     * @param  array<int, ResultadoLinea>  $resultados
     * @return array<int, array<string, mixed>>
     */
    private function movimientos(User $usuario, array $resultados): array
    {
        return $this->procesador->movimientos($resultados, [
            'empresa_id' => $usuario->empresa_id,
            'usuario_id' => $usuario->id,
            'tipo' => TipoMovimiento::Compra,
            'fecha' => now(),
        ]);
    }

    /** @return array<int, ResultadoLinea> */
    private function calcular(array $lineas, bool $bloquear): array
    {
        return $this->procesador->procesar(
            $lineas,
            fn (array $linea, Producto $producto, ?Presentacion $presentacion) => $this->reglas->comprar(
                $producto,
                $presentacion,
                (float) $linea['cantidad'],
                isset($linea['costo_total'])
                    ? (float) $linea['costo_total']
                    : round((float) $linea['cantidad'] * (float) $linea['costo_unitario'], 2),
            ),
            $bloquear,
        );
    }

    /** @param array<int, ResultadoLinea> $resultados */
    private function total(array $resultados): float
    {
        return round(array_sum(array_map(fn (ResultadoLinea $r) => $r->importe, $resultados)), 2);
    }

    private function yaRegistrada(User $usuario, array $data): ?Compra
    {
        if (blank($data['referencia_externa'] ?? null)) {
            return null;
        }

        $existente = $this->compras->porReferencia($usuario->empresa_id, $data['referencia_externa']);

        return $existente ? $this->detalle($existente) : null;
    }
}
