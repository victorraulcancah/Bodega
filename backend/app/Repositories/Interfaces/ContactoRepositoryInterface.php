<?php

namespace App\Repositories\Interfaces;

use App\Enums\TipoContacto;
use App\Models\Contacto;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface ContactoRepositoryInterface
{
    /** Los activos. @param array{buscar?: ?string} $filtros */
    public function paginar(TipoContacto $tipo, array $filtros, int $porPagina): LengthAwarePaginator;

    public function buscar(TipoContacto $tipo, int $id): ?Contacto;

    public function porDocumento(TipoContacto $tipo, string $documento): ?Contacto;

    public function porNombre(TipoContacto $tipo, string $nombre): ?Contacto;

    public function crear(array $data): Contacto;

    public function actualizar(Contacto $contacto, array $data): Contacto;

    /** Si ya aparece en ventas, compras o deudas. */
    public function tieneHistorial(Contacto $contacto): bool;

    public function eliminar(Contacto $contacto): void;
}
