<?php

namespace App\Http\Controllers\Api;

use App\Enums\TipoAbono;
use App\Http\Controllers\Controller;
use App\Models\Abono;
use App\Models\Deuda;
use App\Services\Interfaces\CuentaServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Cuentas por cobrar y por pagar. Cada cambio responde cómo quedaron. */
class CuentaController extends Controller
{
    public function __construct(
        private readonly CuentaServiceInterface $cuentas,
    ) {}

    public function porCobrar(Request $request): JsonResponse
    {
        return $this->listar($request, TipoAbono::Cobro);
    }

    public function porPagar(Request $request): JsonResponse
    {
        return $this->listar($request, TipoAbono::Pago);
    }

    public function editarAbono(Request $request, Abono $abono): JsonResponse
    {
        $datos = $request->validate([
            'monto' => ['required', 'numeric', 'gt:0', 'max:9999999'],
            'medio_pago_id' => ['required', 'integer'],
            // En un pago en efectivo: si el dinero salió del cajón.
            'de_caja' => ['nullable', 'boolean'],
            // Si es de otro turno: si la diferencia se mueve ahora.
            'mover_caja' => ['nullable', 'boolean'],
            'referencia_externa' => ['nullable', 'string', 'max:64'],
        ]);
        $this->cuentas->editarAbono($request->user(), $abono, $datos);

        return $this->pendientes($abono->tipo);
    }

    public function cobrar(Request $request): JsonResponse
    {
        return $this->abonar($request, TipoAbono::Cobro);
    }

    public function pagar(Request $request): JsonResponse
    {
        return $this->abonar($request, TipoAbono::Pago);
    }

    public function crearDeuda(Request $request): JsonResponse
    {
        $datos = $request->validate([
            'proveedor_id' => ['required', 'integer'],
            'concepto' => ['required', 'string', 'max:150'],
            'monto' => ['required', 'numeric', 'gt:0', 'max:9999999'],
            'vence' => ['nullable', 'date_format:Y-m-d'],
        ]);
        $this->cuentas->nuevaDeuda($request->user(), $datos);

        return $this->pendientes(TipoAbono::Pago, 201);
    }

    public function anularDeuda(Deuda $deuda): JsonResponse
    {
        $this->cuentas->anularDeuda($deuda);

        return $this->pendientes(TipoAbono::Pago);
    }

    public function anularAbono(Request $request, Abono $abono): JsonResponse
    {
        $this->cuentas->anularAbono($request->user(), $abono);

        return $this->pendientes($abono->tipo);
    }

    private function abonar(Request $request, TipoAbono $tipo): JsonResponse
    {
        $datos = $request->validate([
            'contacto_id' => ['required', 'integer'],
            'monto' => ['required', 'numeric', 'gt:0', 'max:9999999'],
            'medio_pago_id' => ['required', 'integer'],
            // Solo al pagar en efectivo: si el dinero sale del cajón.
            'de_caja' => ['nullable', 'boolean'],
            'referencia_externa' => ['nullable', 'string', 'max:64'],
        ]);
        $this->cuentas->abonar($request->user(), $tipo, $datos);

        return $this->pendientes($tipo);
    }

    /** Lo pendiente o, con `estado=pagadas`, lo último que se terminó de pagar. */
    private function listar(Request $request, TipoAbono $tipo): JsonResponse
    {
        $filtros = $request->validate(['estado' => ['nullable', 'in:pendientes,pagadas']]);

        return ($filtros['estado'] ?? null) === 'pagadas'
            ? response()->json(['data' => $this->cuentas->saldadas($tipo)])
            : $this->pendientes($tipo);
    }

    private function pendientes(TipoAbono $tipo, int $estado = 200): JsonResponse
    {
        return response()->json(['data' => $this->cuentas->pendientes($tipo)], $estado);
    }
}
