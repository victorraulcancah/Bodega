<?php

namespace App\Http\Controllers\Api\Ventas;

use App\Http\Controllers\Controller;
use App\Http\Requests\AnularRequest;
use App\Http\Requests\Ventas\CotizarCorreccionRequest;
use App\Http\Requests\Ventas\CotizarVentaRequest;
use App\Http\Requests\Ventas\EditarVentaRequest;
use App\Http\Requests\Ventas\EmitirDeVentaRequest;
use App\Http\Requests\Ventas\StoreVentaRequest;
use App\Http\Resources\CotizacionLineaResource;
use App\Http\Resources\VentaResource;
use App\Models\Contacto;
use App\Models\Venta;
use App\Services\Interfaces\ComprobanteServiceInterface;
use App\Services\Interfaces\GeneradorPdfInterface;
use App\Services\Interfaces\VentaServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Validation\Rule;

class VentaController extends Controller
{
    public function __construct(
        private readonly VentaServiceInterface $ventas,
    ) {}

    /** Las ventas y, en `resumen`, el total y la ganancia de lo filtrado. */
    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'desde' => ['nullable', 'date_format:Y-m-d'],
            'hasta' => ['nullable', 'date_format:Y-m-d'],
            'medio_pago_id' => ['nullable', 'integer'],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        $resumen = $this->ventas->resumen($filtros);

        if (! $request->user()->puede('ganancias.ver')) {
            $resumen['ganancia'] = null;
        }

        return VentaResource::collection($this->ventas->listar($filtros, (int) ($filtros['por_pagina'] ?? 20)))
            ->additional(['resumen' => $resumen]);
    }

    /** Lo que compró un cliente en un día, con el total de ese día. */
    public function deCliente(Request $request, Contacto $contacto): AnonymousResourceCollection
    {
        $fecha = $request->validate(['fecha' => ['required', 'date_format:Y-m-d']])['fecha'];
        $filtros = ['desde' => $fecha, 'hasta' => $fecha, 'cliente_id' => $contacto->id];

        $resumen = $this->ventas->resumen($filtros);

        if (! $request->user()->puede('ganancias.ver')) {
            $resumen['ganancia'] = null;
        }

        return VentaResource::collection($this->ventas->listar($filtros, 100))
            ->additional(['resumen' => $resumen]);
    }

    public function show(Venta $venta): VentaResource
    {
        return new VentaResource($this->ventas->detalle($venta));
    }

    /** La nota de venta para imprimir o compartir. */
    public function pdf(Request $request, Venta $venta, GeneradorPdfInterface $pdf): Response
    {
        $formato = $request->validate(['formato' => ['nullable', Rule::in(GeneradorPdfInterface::FORMATOS)]])['formato'] ?? 'ticket';

        return response($pdf->notaDeVenta($venta, $formato), 200, [
            'Content-Type' => 'application/pdf',
            'Content-Disposition' => "inline; filename=\"{$venta->numeroCompleto()}-{$formato}.pdf\"",
        ]);
    }

    public function cotizar(CotizarVentaRequest $request): JsonResponse
    {
        $cotizacion = $this->ventas->cotizar($request->user(), $request->validated());

        return response()->json(['data' => [
            'total' => $cotizacion['total'],
            'subtotal' => $cotizacion['subtotal'],
            'descuento' => $cotizacion['descuento'],
            'regalos' => $cotizacion['regalos'],
            'ganancia' => $request->user()->puede('ganancias.ver') ? $cotizacion['ganancia'] : null,
            'lineas' => CotizacionLineaResource::collection($cotizacion['lineas']),
        ]]);
    }

    /** Cómo quedaría la venta corregida, antes de guardarla. */
    public function cotizarCorreccion(CotizarCorreccionRequest $request, Venta $venta): JsonResponse
    {
        $cotizacion = $this->ventas->cotizarCorreccion($request->user(), $venta, $request->validated());

        return response()->json(['data' => [
            'total' => $cotizacion['total'],
            'subtotal' => $cotizacion['subtotal'],
            'descuento' => $cotizacion['descuento'],
            'regalos' => $cotizacion['regalos'],
            'ganancia' => $request->user()->puede('ganancias.ver') ? $cotizacion['ganancia'] : null,
            'lineas' => CotizacionLineaResource::collection($cotizacion['lineas']),
            // Si es de otro turno, la app pregunta si el dinero se mueve ahora.
            'del_turno' => $cotizacion['del_turno'],
        ]]);
    }

    public function update(EditarVentaRequest $request, Venta $venta): VentaResource
    {
        return new VentaResource(
            $this->ventas->editar($request->user(), $venta, $request->validated()),
        );
    }

    /** Boleta o factura de una venta que quedó como nota de venta. */
    public function emitirComprobante(
        EmitirDeVentaRequest $request,
        Venta $venta,
        ComprobanteServiceInterface $comprobantes,
    ): VentaResource {
        $comprobantes->emitirDeVenta($request->user(), $venta, $request->validated('comprobante'));

        return new VentaResource($this->ventas->detalle($venta));
    }

    public function anular(AnularRequest $request, Venta $venta): VentaResource
    {
        return new VentaResource(
            $this->ventas->anular($request->user(), $venta, $request->validated('motivo')),
        );
    }

    /** 201 si se cobró; 200 si la referencia ya existía. */
    public function store(StoreVentaRequest $request): JsonResponse
    {
        $venta = $this->ventas->registrar($request->user(), $request->validated());

        return (new VentaResource($venta))
            ->response()
            ->setStatusCode($venta->wasRecentlyCreated ? 201 : 200);
    }
}
