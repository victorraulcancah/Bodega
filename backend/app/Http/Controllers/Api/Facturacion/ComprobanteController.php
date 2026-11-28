<?php

namespace App\Http\Controllers\Api\Facturacion;

use App\Enums\EstadoSunat;
use App\Http\Controllers\Controller;
use App\Http\Requests\Facturacion\EmitirComprobanteRequest;
use App\Http\Requests\Facturacion\EmitirNotaRequest;
use App\Http\Resources\ComprobanteResource;
use App\Models\Comprobante;
use App\Services\Interfaces\ComprobanteServiceInterface;
use App\Services\Interfaces\GeneradorPdfInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Validation\Rule;

class ComprobanteController extends Controller
{
    public function __construct(
        private readonly ComprobanteServiceInterface $comprobantes,
    ) {}

    /** Los motivos de las notas y si la bodega ya puede emitir. */
    public function catalogos(Request $request): JsonResponse
    {
        return response()->json(['data' => [
            ...$this->comprobantes->situacion($request->user()->empresa),
            'motivos_credito' => config('facturacion.motivos_credito'),
            'motivos_debito' => config('facturacion.motivos_debito'),
            'boleta_exige_cliente_desde' => config('facturacion.boleta_exige_cliente_desde'),
        ]]);
    }

    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'tipo' => ['nullable', Rule::in(['factura', 'boleta', 'nota_credito', 'nota_debito'])],
            'estado' => ['nullable', Rule::enum(EstadoSunat::class)],
            'desde' => ['nullable', 'date_format:Y-m-d'],
            'hasta' => ['nullable', 'date_format:Y-m-d'],
            'buscar' => ['nullable', 'string', 'max:100'],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        return ComprobanteResource::collection(
            $this->comprobantes->listar($filtros, (int) ($filtros['por_pagina'] ?? 20)),
        );
    }

    /** 201 si se emitió; 200 si la referencia ya existía. */
    public function store(EmitirComprobanteRequest $request): JsonResponse
    {
        return $this->emitido($this->comprobantes->emitir($request->user(), $request->datos()));
    }

    public function storeNota(EmitirNotaRequest $request): JsonResponse
    {
        return $this->emitido($this->comprobantes->emitirNota($request->user(), $request->datos()));
    }

    public function show(Comprobante $comprobante): ComprobanteResource
    {
        return new ComprobanteResource($this->comprobantes->detalle($comprobante));
    }

    public function enviar(Comprobante $comprobante): ComprobanteResource
    {
        return new ComprobanteResource($this->comprobantes->enviar($comprobante));
    }

    public function pdf(Request $request, Comprobante $comprobante, GeneradorPdfInterface $pdf): Response
    {
        $formato = $request->validate(['formato' => ['nullable', Rule::in(GeneradorPdfInterface::FORMATOS)]])['formato'] ?? 'ticket';

        return $this->archivo(
            $pdf->generar($comprobante, $formato),
            'application/pdf',
            "{$comprobante->nombre_archivo}-{$formato}.pdf",
        );
    }

    public function xml(Comprobante $comprobante): Response
    {
        return $this->archivo((string) $comprobante->xml, 'application/xml', "{$comprobante->nombre_archivo}.xml");
    }

    public function cdr(Comprobante $comprobante): Response
    {
        abort_if($comprobante->cdr === null, 404, 'SUNAT todavía no ha entregado la constancia.');

        return $this->archivo(base64_decode($comprobante->cdr), 'application/zip', "R-{$comprobante->nombre_archivo}.zip");
    }

    private function emitido(Comprobante $comprobante): JsonResponse
    {
        return (new ComprobanteResource($this->comprobantes->detalle($comprobante)))
            ->response()
            ->setStatusCode($comprobante->wasRecentlyCreated ? 201 : 200);
    }

    private function archivo(string $contenido, string $tipo, string $nombre): Response
    {
        return response($contenido, 200, [
            'Content-Type' => $tipo,
            'Content-Disposition' => "inline; filename=\"{$nombre}\"",
        ]);
    }
}
