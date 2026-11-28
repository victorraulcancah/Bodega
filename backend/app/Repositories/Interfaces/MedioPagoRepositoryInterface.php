<?php

namespace App\Repositories\Interfaces;

use App\Enums\TipoPago;
use App\Models\MedioPago;
use Illuminate\Database\Eloquent\Collection;

interface MedioPagoRepositoryInterface
{
    /** Crea los iniciales si la bodega todavía no tiene ninguno. */
    public function asegurarPredeterminados(int $empresaId): void;

    public function listar(int $empresaId, bool $soloActivos): Collection;

    public function buscar(int $empresaId, int $id): ?MedioPago;

    public function existeNombre(int $empresaId, string $nombre, ?int $excepto = null): bool;

    /** Si queda algún otro medio activo de ese tipo. */
    public function hayOtroActivo(MedioPago $medio, TipoPago $tipo): bool;

    public function crear(array $data): MedioPago;

    public function actualizar(MedioPago $medio, array $data): MedioPago;

    /** Si ya se cobró o pagó con él. */
    public function enUso(MedioPago $medio): bool;

    public function eliminar(MedioPago $medio): void;
}
