<?php

namespace App\Http\Controllers\Api\Facturacion;

use App\Enums\TipoComprobante;
use App\Http\Controllers\Controller;
use App\Support\Ubigeos;
use App\Http\Requests\Facturacion\GuardarConfiguracionRequest;
use App\Http\Requests\Facturacion\GuardarSerieRequest;
use App\Http\Resources\ConfiguracionSunatResource;
use App\Models\Serie;
use App\Services\Interfaces\ConfiguracionSunatServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Datos SUNAT y series de la empresa. Solo el dueño. */
class ConfiguracionController extends Controller
{
    public function __construct(
        private readonly ConfiguracionSunatServiceInterface $configuracion,
    ) {}

    public function show(Request $request): JsonResponse
    {
        $actual = $this->configuracion->obtener($request->user()->empresa);

        return response()->json(['data' => $actual ? new ConfiguracionSunatResource($actual) : null]);
    }

    /** POST (no PUT) porque lleva el archivo del certificado. */
    public function store(GuardarConfiguracionRequest $request): JsonResponse
    {
        $resultado = $this->configuracion->guardar(
            $request->user()->empresa,
            $request->safe()->except('certificado'),
            $request->file('certificado'),
        );

        return response()->json([
            'data' => new ConfiguracionSunatResource($resultado['configuracion']),
            'advertencias' => $resultado['advertencias'],
        ]);
    }

    public function series(Request $request): JsonResponse
    {
        return response()->json([
            'data' => $this->configuracion->series($request->user()->empresa)->map($this->presentarSerie(...)),
        ]);
    }

    public function guardarSerie(GuardarSerieRequest $request): JsonResponse
    {
        $serie = $this->configuracion->guardarSerie(
            $request->user()->empresa,
            TipoComprobante::desdeClave($request->validated('tipo')),
            $request->validated('serie'),
            (int) $request->validated('ultimo_numero'),
        );

        return response()->json(['data' => $this->presentarSerie($serie)]);
    }

    /** @return array<string, mixed> */
    private function presentarSerie(Serie $serie): array
    {
        return [
            'tipo' => $serie->tipo_doc->clave(),
            'serie' => $serie->serie,
            'ultimo_numero' => $serie->ultimo_numero,
            'entorno' => $serie->entorno->value,
        ];
    }

    /** Los distritos, para elegir la dirección fiscal de una lista. */
    public function ubigeos(): \Illuminate\Http\JsonResponse
    {
        return response()->json(['data' => Ubigeos::todos()]);
    }
}
