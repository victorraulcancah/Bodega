<?php

namespace App\Services\Inventario;

use App\Models\Presentacion;
use App\Models\Producto;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use Closure;
use Illuminate\Support\Collection;
use Illuminate\Validation\ValidationException;

/** Aplica las líneas de una compra o venta sobre el stock de la bodega. */
class ProcesadorLineas
{
    public function __construct(
        private readonly ProductoRepositoryInterface $productos,
    ) {}

    /**
     * Cada línea parte del stock que dejó la anterior. Es todo o nada: si una no
     * se puede, se lanza el error y no se guarda ninguna.
     *
     * Cada línea indica `presentacion_id` o, si es suelta, `producto_id`.
     *
     * @param  array<int, array<string, mixed>>  $lineas
     * @param  Closure(array<string, mixed>, Producto, ?Presentacion): ResultadoLinea  $regla
     * @param  bool  $bloquear  true al guardar; debe ir dentro de una transacción
     * @param  Collection<int, Producto>|null  $ya  productos ya cargados, con su stock en memoria
     * @return array<int, ResultadoLinea>
     */
    public function procesar(array $lineas, Closure $regla, bool $bloquear, ?Collection $ya = null): array
    {
        // Los datos ya validados pueden venir con los índices desordenados (lo
        // suelto y los empaques se validan con reglas distintas). El orden es el
        // pedido: así se responde y así se descuenta.
        ksort($lineas);
        $lineas = array_values($lineas);
        $productoDe = [];

        foreach ($lineas as $i => $linea) {
            if (isset($linea['presentacion_id'])) {
                $presentacion = $this->productos->presentacion((int) $linea['presentacion_id'])
                    ?? $this->fallar("lineas.{$i}.presentacion_id", 'Esa presentación no existe.');
                $productoDe[$i] = $presentacion->producto_id;
            } else {
                $productoDe[$i] = (int) $linea['producto_id'];
            }
        }

        $faltan = array_values(array_diff(array_unique($productoDe), $ya?->keys()->all() ?? []));
        $productos = $this->productos->porIds($faltan, $bloquear);

        foreach ($ya ?? [] as $id => $producto) {
            $productos->put($id, $producto);
        }

        $resultados = [];

        foreach ($lineas as $i => $linea) {
            $producto = $productos->get($productoDe[$i])
                ?? $this->fallar("lineas.{$i}.producto_id", 'Ese producto no existe.');
            $presentacion = isset($linea['presentacion_id'])
                ? $producto->presentaciones->firstWhere('id', (int) $linea['presentacion_id'])
                : null;

            if (! $producto->activo) {
                $this->fallar("lineas.{$i}", "{$producto->nombre} fue eliminado.");
            }

            try {
                $resultados[] = $regla($linea, $producto, $presentacion);
            } catch (ErrorInventario $e) {
                $this->fallar("lineas.{$i}", "{$producto->nombre}: {$e->getMessage()}");
            }
        }

        return $resultados;
    }

    /**
     * Guarda el stock y el costo nuevos de los productos tocados.
     *
     * @param  array<int, ResultadoLinea>  $resultados
     * @return array<int, Producto>
     */
    public function guardarStock(array $resultados): array
    {
        $tocados = [];

        foreach ($resultados as $resultado) {
            $tocados[$resultado->producto->id] = $resultado->producto;
        }

        foreach ($tocados as $producto) {
            $this->productos->guardar($producto);
        }

        return array_values($tocados);
    }

    /**
     * Las filas del kardex de esas líneas.
     *
     * @param  array<int, ResultadoLinea>  $resultados
     * @param  array<string, mixed>  $comun  tipo, fecha, empresa y usuario
     * @return array<int, array<string, mixed>>
     */
    public function movimientos(array $resultados, array $comun): array
    {
        return array_map(fn (ResultadoLinea $r) => [
            ...$comun,
            'producto_id' => $r->producto->id,
            'presentacion_id' => $r->presentacionId,
            'producto_nombre' => $r->producto->nombre,
            'presentacion_nombre' => $r->presentacion,
            'codigo_sunat' => $r->unidadSunat,
            'tipo_igv' => $r->tipoIgv ?? $r->producto->tipo_igv,
            'cantidad' => $r->cantidad,
            'unidades_base' => $r->unidadesBase,
            'importe' => $r->importe,
            'ganancia' => $r->ganancia,
            'stock_resultante' => $r->stockResultante,
            'suelto' => $r->suelto,
            'descuento' => $r->descuento,
            'regalo' => $r->regalo,
        ], $resultados);
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }
}
