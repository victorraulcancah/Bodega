<?php

namespace App\Services\Implementations;

use App\Enums\TipoMovimiento;
use App\Models\Compra;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use App\Repositories\Interfaces\CompraRepositoryInterface;
use App\Services\Interfaces\CompraServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Inventario\ProcesadorLineas;
use App\Services\Inventario\ReglasInventario;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;

class CompraService implements CompraServiceInterface
{
    public function __construct(
        private readonly CompraRepositoryInterface $compras,
        private readonly ProcesadorLineas $procesador,
        private readonly ReglasInventario $reglas,
        private readonly NotificadorInterface $notificador,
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

        try {
            [$compra, $productos] = DB::transaction(function () use ($usuario, $data) {
                $resultados = $this->calcular($data['lineas'], true);
                $productos = $this->procesador->guardarStock($resultados);
                $fecha = now();

                $compra = $this->compras->crear([
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'fecha' => $fecha,
                    'total' => $this->total($resultados),
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                ], $this->procesador->movimientos($resultados, [
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'tipo' => TipoMovimiento::Compra,
                    'fecha' => $fecha,
                ]));

                return [$compra, $productos];
            }, 3);
        } catch (UniqueConstraintViolationException $e) {
            // Dos reintentos a la vez con la misma referencia: gana el primero.
            return $this->yaRegistrada($usuario, $data) ?? throw $e;
        }

        $this->notificador->stockActualizado($usuario->empresa_id, $productos);

        return $this->detalle($compra);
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
