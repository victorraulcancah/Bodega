<?php

namespace App\Repositories\Implementations;

use App\Models\ConfiguracionSunat;
use App\Repositories\Interfaces\ConfiguracionSunatRepositoryInterface;

class ConfiguracionSunatRepository implements ConfiguracionSunatRepositoryInterface
{
    public function deEmpresa(int $empresaId): ?ConfiguracionSunat
    {
        return ConfiguracionSunat::where('empresa_id', $empresaId)->first();
    }

    public function guardar(int $empresaId, array $data): ConfiguracionSunat
    {
        $config = $this->deEmpresa($empresaId) ?? new ConfiguracionSunat(['empresa_id' => $empresaId]);
        $config->fill($data)->save();

        return $config;
    }
}
