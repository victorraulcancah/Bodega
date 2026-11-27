<?php

namespace App\Services\Interfaces;

use App\Enums\TipoComprobante;
use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use App\Models\Serie;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\UploadedFile;

interface ConfiguracionSunatServiceInterface
{
    public function obtener(Empresa $empresa): ?ConfiguracionSunat;

    /**
     * @param array<string, mixed> $data
     * @return array{configuracion: ConfiguracionSunat, advertencias: array<int, string>}
     */
    public function guardar(Empresa $empresa, array $data, ?UploadedFile $certificado): array;

    /** @return Collection<int, Serie> las del entorno configurado */
    public function series(Empresa $empresa): Collection;

    /** Crea una serie o fija desde qué número continúa. */
    public function guardarSerie(Empresa $empresa, TipoComprobante $tipo, string $serie, int $ultimoNumero): Serie;
}
