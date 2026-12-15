<?php

namespace App\Http\Controllers\Api;

use App\Enums\TipoContacto;
use App\Http\Controllers\Controller;
use App\Models\Contacto;
use App\Services\Interfaces\CreditoServiceInterface;
use App\Services\Interfaces\GeneradorPdfInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;

/** El estado de cuenta de un cliente. Cada cambio responde cómo quedó. */
class CreditoController extends Controller
{
    public function __construct(
        private readonly CreditoServiceInterface $credito,
    ) {}

    public function estado(Contacto $contacto): JsonResponse
    {
        return $this->responder($this->cliente($contacto));
    }

    public function pdf(Request $request, Contacto $contacto, GeneradorPdfInterface $pdf): Response
    {
        $estado = $this->credito->estado($this->cliente($contacto));

        return response($pdf->estadoDeCuenta($request->user()->empresa_id, $estado), 200, [
            'Content-Type' => 'application/pdf',
            'Content-Disposition' => "inline; filename=\"estado-de-cuenta-{$contacto->id}.pdf\"",
        ]);
    }

    public function linea(Request $request, Contacto $contacto): JsonResponse
    {
        $datos = $request->validate(['limite_credito' => ['present', 'nullable', 'numeric', 'min:0', 'max:9999999']]);
        $limite = $datos['limite_credito'];
        $this->credito->fijarLinea($this->cliente($contacto), $limite === null ? null : (float) $limite);

        return $this->responder($contacto);
    }

    public function anticipar(Request $request, Contacto $contacto): JsonResponse
    {
        $this->credito->anticipar($request->user(), $this->cliente($contacto), $this->dinero($request));

        return $this->responder($contacto);
    }

    public function devolver(Request $request, Contacto $contacto): JsonResponse
    {
        $this->credito->devolver($request->user(), $this->cliente($contacto), $this->dinero($request));

        return $this->responder($contacto);
    }

    /** @return array<string, mixed> */
    private function dinero(Request $request): array
    {
        return $request->validate([
            'monto' => ['required', 'numeric', 'gt:0', 'max:9999999'],
            'medio_pago_id' => ['required', 'integer'],
            // Al devolver en efectivo: si el dinero sale del cajón.
            'de_caja' => ['nullable', 'boolean'],
            'referencia_externa' => ['nullable', 'string', 'max:64'],
        ]);
    }

    private function cliente(Contacto $contacto): Contacto
    {
        abort_unless($contacto->tipo === TipoContacto::Cliente, 404);

        return $contacto;
    }

    private function responder(Contacto $contacto): JsonResponse
    {
        return response()->json(['data' => $this->credito->estado($contacto)]);
    }
}
