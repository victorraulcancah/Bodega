<?php

namespace App\Services\Interfaces;

use App\Models\MedioPago;
use App\Models\User;
use Illuminate\Database\Eloquent\Collection;

/** Las formas de pago de cada bodega. */
interface MedioPagoServiceInterface
{
    public function listar(User $usuario, bool $soloActivos): Collection;

    public function crear(User $usuario, array $data): MedioPago;

    /** Cambia nombre, dato o si está activo. El tipo no se cambia. */
    public function actualizar(MedioPago $medio, array $data): MedioPago;

    /** El medio con el que se va a cobrar; falla si no es de la bodega o está apagado. */
    public function paraCobrar(User $usuario, int $id): MedioPago;

    /** Solo el que nunca se usó; los demás se apagan. */
    public function eliminar(MedioPago $medio): void;
}
