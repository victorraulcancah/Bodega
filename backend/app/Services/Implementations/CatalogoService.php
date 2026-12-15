<?php

namespace App\Services\Implementations;

use App\Enums\TipoClasificacion;
use App\Enums\TipoMovimiento;
use App\Enums\UnidadBase;
use App\Models\Clasificacion;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use App\Repositories\Interfaces\ClasificacionRepositoryInterface;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use App\Services\Interfaces\CatalogoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\PlanServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CatalogoService implements CatalogoServiceInterface
{
    public function __construct(
        private readonly ProductoRepositoryInterface $productos,
        private readonly ClasificacionRepositoryInterface $clasificaciones,
        private readonly NotificadorInterface $notificador,
        private readonly PlanServiceInterface $planes,
    ) {}

    public function clasificaciones(TipoClasificacion $tipo): Collection
    {
        return $this->clasificaciones->arbol($tipo);
    }

    public function crearClasificacion(User $usuario, array $data): Clasificacion
    {
        $tipo = TipoClasificacion::from($data['tipo']);
        $nombre = trim($data['nombre']);
        $padreId = isset($data['padre_id']) ? (int) $data['padre_id'] : null;

        if ($padreId !== null) {
            $this->exigirClasificacion('padre_id', $padreId, $tipo, null);
        }

        return $this->clasificaciones->porNombre($tipo, $padreId, $nombre)
            ?? $this->clasificaciones->crear([
                'empresa_id' => $usuario->empresa_id,
                'tipo' => $tipo,
                'padre_id' => $padreId,
                'nombre' => $nombre,
            ]);
    }

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->productos->paginar($filtros, $porPagina);
    }

    public function detalle(Producto $producto): Producto
    {
        return $this->productos->cargarDetalle($producto);
    }

    public function crearProducto(User $usuario, array $data): Producto
    {
        $nombre = trim($data['nombre']);

        if ($this->productos->existeNombre($nombre)) {
            $this->fallar('nombre', 'Ya existe un producto con ese nombre.');
        }

        $this->planes->exigir($usuario->empresa, 'productos');
        $this->validarClasificaciones($data);
        $unidad = UnidadBase::from($data['unidad_base']);
        $presentaciones = $this->prepararPresentaciones($unidad, $data['presentaciones']);

        try {
            $producto = DB::transaction(fn () => $this->productos->crear([
                'empresa_id' => $usuario->empresa_id,
                'nombre' => $nombre,
                'categoria_id' => $data['categoria_id'],
                'subcategoria_id' => $data['subcategoria_id'] ?? null,
                'marca_id' => $data['marca_id'] ?? null,
                'submarca_id' => $data['submarca_id'] ?? null,
                'unidad_base' => $unidad,
                'tipo_igv' => $data['tipo_igv'] ?? 'gravado',
            ], $presentaciones));
        } catch (UniqueConstraintViolationException) {
            // Alguien guardó el mismo nombre o código en el mismo instante.
            $this->fallar('nombre', 'Ese nombre o código de barras ya está registrado.');
        }

        $this->notificador->stockActualizado($producto->empresa_id, [$producto]);

        return $this->detalle($producto);
    }

    public function porCodigo(string $codigo): ?Presentacion
    {
        $codigo = trim($codigo);

        return $codigo === '' ? null : $this->productos->presentacionPorCodigo($codigo);
    }

    public function asignarCodigo(Presentacion $presentacion, string $codigo): Producto
    {
        $codigo = trim($codigo);
        $usado = $this->porCodigo($codigo);

        if ($usado !== null && $usado->id !== $presentacion->id) {
            $this->fallar('codigo_barras', $this->yaEsDe($codigo, $usado));
        }

        try {
            $this->productos->actualizarPresentacion($presentacion, ['codigo_barras' => $codigo]);
        } catch (UniqueConstraintViolationException) {
            $this->fallar('codigo_barras', "El código {$codigo} ya está registrado.");
        }

        return $this->detalle($presentacion->producto);
    }

    public function movimientos(Producto $producto, int $porPagina): LengthAwarePaginator
    {
        return $this->productos->movimientos($producto, $porPagina);
    }

    public function kardex(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->productos->kardex($filtros, $porPagina);
    }

    public function actualizarProducto(Producto $producto, array $data): Producto
    {
        $this->exigirActivo($producto);
        $nombre = trim($data['nombre']);

        if ($this->productos->existeNombre($nombre, $producto->id)) {
            $this->fallar('nombre', 'Ya existe un producto con ese nombre.');
        }

        $this->validarClasificaciones($data);
        $unidad = UnidadBase::from($data['unidad_base']);

        if ($unidad !== $producto->unidad_base
            && ($producto->stock > 0 || $this->productos->tieneMovimientos($producto))) {
            $this->fallar('unidad_base', 'La unidad no se cambia cuando el producto ya tiene movimientos.');
        }

        $presentaciones = $this->prepararPresentaciones($unidad, $data['presentaciones'], $producto);

        try {
            DB::transaction(function () use ($producto, $data, $nombre, $unidad, $presentaciones) {
                $this->productos->actualizar($producto, [
                    'nombre' => $nombre,
                    'categoria_id' => $data['categoria_id'],
                    'subcategoria_id' => $data['subcategoria_id'] ?? null,
                    'marca_id' => $data['marca_id'] ?? null,
                    'submarca_id' => $data['submarca_id'] ?? null,
                    'unidad_base' => $unidad,
                    'tipo_igv' => $data['tipo_igv'] ?? $producto->tipo_igv,
                ]);
                $this->productos->sincronizarPresentaciones($producto, $presentaciones);
            });
        } catch (UniqueConstraintViolationException) {
            $this->fallar('nombre', 'Ese nombre o código de barras ya está registrado.');
        }

        $this->notificador->stockActualizado($producto->empresa_id, [$producto]);

        return $this->detalle($producto->refresh());
    }

    public function eliminarProducto(Producto $producto): void
    {
        $this->exigirActivo($producto);

        if ($producto->stock > 0.0005) {
            $this->fallar('producto', 'Aún tiene stock: ajústalo a cero antes de eliminarlo.');
        }

        $empresa = $producto->empresa_id;

        $this->productos->tieneMovimientos($producto)
            ? $this->productos->ocultar($producto)
            : $this->productos->eliminar($producto);

        // Sin lista: las demás pantallas vuelven a pedir todo y deja de salir.
        $this->notificador->stockActualizado($empresa, []);
    }

    public function cambiarPrecio(Presentacion $presentacion, float $precio): Producto
    {
        $this->exigirActivo($presentacion->producto);

        if (! $presentacion->se_vende) {
            $this->fallar('precio_venta', 'Esa presentación no se vende.');
        }

        $this->productos->actualizarPresentacion($presentacion, ['precio_venta' => round($precio, 2)]);
        $this->notificador->stockActualizado($presentacion->empresa_id, [$presentacion->producto]);

        return $this->detalle($presentacion->producto);
    }

    public function ajustarStock(User $usuario, Producto $producto, float $contado, string $motivo): Producto
    {
        $ajustado = DB::transaction(function () use ($usuario, $producto, $contado, $motivo) {
            $producto = $this->productos->porIds([$producto->id], true)->first();
            $this->exigirActivo($producto);
            $contado = round($contado, 3);

            if (! $producto->unidad_base->fraccionable() && abs($contado - round($contado)) > 0.00001) {
                $this->fallar('stock', 'Se cuenta en unidades enteras.');
            }

            $diferencia = round($contado - $producto->stock, 3);

            if (abs($diferencia) < 0.0005) {
                $this->fallar('stock', 'Es el mismo stock que ya figura.');
            }

            $producto->stock = $contado;
            $this->productos->guardar($producto);
            $this->productos->anotarMovimientos([[
                'empresa_id' => $producto->empresa_id,
                'producto_id' => $producto->id,
                'usuario_id' => $usuario->id,
                'tipo' => TipoMovimiento::Ajuste,
                'fecha' => now(),
                'producto_nombre' => $producto->nombre,
                'presentacion_nombre' => $producto->unidad_base->nombre(),
                'cantidad' => $diferencia,
                // Con signo: negativo es lo que faltaba.
                'unidades_base' => $diferencia,
                'importe' => round(abs($diferencia) * $producto->costo_promedio, 2),
                'stock_resultante' => $contado,
                'motivo' => $motivo,
            ]]);

            return $producto;
        }, 3);

        $this->notificador->stockActualizado($usuario->empresa_id, [$ajustado]);

        return $this->detalle($ajustado);
    }

    public function resumenAlmacen(): array
    {
        return $this->productos->resumenAlmacen();
    }

    public function renombrarClasificacion(Clasificacion $clasificacion, string $nombre): Clasificacion
    {
        $nombre = trim($nombre);
        $otra = $this->clasificaciones->porNombre($clasificacion->tipo, $clasificacion->padre_id, $nombre);

        if ($otra !== null && $otra->id !== $clasificacion->id) {
            $this->fallar('nombre', 'Ya existe una con ese nombre.');
        }

        return $this->clasificaciones->actualizar($clasificacion, ['nombre' => $nombre]);
    }

    public function eliminarClasificacion(Clasificacion $clasificacion): void
    {
        if ($this->clasificaciones->enUso($clasificacion)) {
            $this->fallar('clasificacion', 'Hay productos que la usan: cámbialos antes de borrarla.');
        }

        $this->clasificaciones->eliminar($clasificacion);
    }

    private function exigirActivo(Producto $producto): void
    {
        if (! $producto->activo) {
            $this->fallar('producto', 'Ese producto fue eliminado.');
        }
    }

    /** La categoría y la marca son de la bodega, y cada hija es de su padre. */
    private function validarClasificaciones(array $data): void
    {
        foreach ([
            ['categoria_id', 'subcategoria_id', TipoClasificacion::Categoria],
            ['marca_id', 'submarca_id', TipoClasificacion::Marca],
        ] as [$principal, $hija, $tipo]) {
            $padreId = isset($data[$principal]) ? (int) $data[$principal] : null;

            if ($padreId !== null) {
                $this->exigirClasificacion($principal, $padreId, $tipo, null);
            }

            if (isset($data[$hija])) {
                if ($padreId === null) {
                    $this->fallar($hija, 'Elige primero la principal.');
                }

                $this->exigirClasificacion($hija, (int) $data[$hija], $tipo, $padreId);
            }
        }
    }

    private function exigirClasificacion(string $campo, int $id, TipoClasificacion $tipo, ?int $padreId): void
    {
        $clasificacion = $this->clasificaciones->buscar($id);

        if ($clasificacion === null || $clasificacion->tipo !== $tipo || $clasificacion->padre_id !== $padreId) {
            $this->fallar($campo, 'La opción elegida no es válida.');
        }
    }

    /**
     * @param  array<int, array<string, mixed>>  $presentaciones
     * @return array<int, array<string, mixed>>
     */
    private function prepararPresentaciones(UnidadBase $unidad, array $presentaciones, ?Producto $producto = null): array
    {
        // Al editar, las que ya son de este producto.
        $propias = $producto?->presentaciones()->pluck('id')->all() ?? [];
        $bases = 0;
        $seVende = false;
        $seCompra = false;
        $listas = [];

        foreach (array_values($presentaciones) as $i => $p) {
            $factor = round((float) $p['factor'], 3);
            $precio = $p['se_vende'] ? round((float) ($p['precio_venta'] ?? 0), 2) : 0.0;
            $codigo = trim((string) ($p['codigo_barras'] ?? ''));

            if (! $unidad->fraccionable() && abs($factor - round($factor)) > 0.00001) {
                $this->fallar("presentaciones.{$i}.factor", 'Debe contener un número entero de unidades.');
            }

            if ($p['se_vende'] && $precio <= 0) {
                $this->fallar("presentaciones.{$i}.precio_venta", 'Pon el precio de venta.');
            }

            $id = isset($p['id']) ? (int) $p['id'] : null;

            if ($id !== null && ! in_array($id, $propias, true)) {
                $this->fallar("presentaciones.{$i}.id", 'Esa presentación no es de este producto.');
            }

            if ($codigo !== '' && ($usado = $this->porCodigo($codigo)) !== null && $usado->producto_id !== $producto?->id) {
                $this->fallar("presentaciones.{$i}.codigo_barras", $this->yaEsDe($codigo, $usado));
            }

            $bases += abs($factor - 1) < 0.0005 ? 1 : 0;
            $seVende = $seVende || $p['se_vende'];
            $seCompra = $seCompra || $p['se_compra'];

            $listas[] = [
                ...($id === null ? [] : ['id' => $id]),
                'nombre' => trim($p['nombre']),
                'codigo_sunat' => $p['codigo_sunat'] ?? $unidad->codigoSunat(),
                'factor' => $factor,
                'se_compra' => $p['se_compra'],
                'se_vende' => $p['se_vende'],
                'precio_venta' => $precio,
                'codigo_barras' => $codigo === '' ? null : $codigo,
            ];
        }

        if ($bases !== 1) {
            $this->fallar('presentaciones', 'Debe haber una sola presentación de 1 (la unidad base).');
        }

        if (! $seVende) {
            $this->fallar('presentaciones', 'Pon el precio de al menos una presentación que se venda.');
        }

        if (! $seCompra) {
            $this->fallar('presentaciones', 'Marca en qué presentación compras el producto.');
        }

        return $listas;
    }

    private function yaEsDe(string $codigo, Presentacion $presentacion): string
    {
        return "El código {$codigo} ya es de {$presentacion->producto->nombre} ({$presentacion->nombre}).";
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }
}
