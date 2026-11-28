<?php

namespace App\Repositories\Interfaces;

use App\Enums\TipoClasificacion;
use App\Models\Clasificacion;
use Illuminate\Database\Eloquent\Collection;

interface ClasificacionRepositoryInterface
{
    /** Las principales, cada una con sus hijas. */
    public function arbol(TipoClasificacion $tipo): Collection;

    public function buscar(int $id): ?Clasificacion;

    public function porNombre(TipoClasificacion $tipo, ?int $padreId, string $nombre): ?Clasificacion;

    public function crear(array $data): Clasificacion;

    public function actualizar(Clasificacion $clasificacion, array $data): Clasificacion;

    /** Si algún producto la usa, a ella o a sus hijas. */
    public function enUso(Clasificacion $clasificacion): bool;

    public function eliminar(Clasificacion $clasificacion): void;
}
