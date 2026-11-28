<?php

namespace App\Services\Interfaces;

use App\Enums\TipoContacto;
use App\Models\Contacto;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

/** Los clientes y proveedores de una bodega. */
interface ContactoServiceInterface
{
    public function listar(TipoContacto $tipo, array $filtros, int $porPagina): LengthAwarePaginator;

    public function crear(User $usuario, TipoContacto $tipo, array $data): Contacto;

    public function actualizar(Contacto $contacto, array $data): Contacto;

    /** Lo borra; si ya tiene historial, solo lo oculta. */
    public function eliminar(Contacto $contacto): void;

    /** El contacto de ese id; falla en [$campo] si no existe. */
    public function exigir(TipoContacto $tipo, int $id, string $campo): Contacto;

    /**
     * Encuentra a quien se nombra (por documento o nombre) o lo anota. Así los
     * clientes de boletas y fiados quedan guardados solos.
     */
    public function reconocer(
        User $usuario,
        TipoContacto $tipo,
        string $nombre,
        ?string $documento = null,
        ?string $direccion = null,
    ): Contacto;
}
