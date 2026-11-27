<?php

namespace App\Repositories\Interfaces;

use App\Models\ConfiguracionSunat;

interface ConfiguracionSunatRepositoryInterface
{
    public function deEmpresa(int $empresaId): ?ConfiguracionSunat;

    /** @param array<string, mixed> $data */
    public function guardar(int $empresaId, array $data): ConfiguracionSunat;
}
