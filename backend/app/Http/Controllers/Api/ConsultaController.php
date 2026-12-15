<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Interfaces\ConsultaDocumentoServiceInterface;
use Illuminate\Http\JsonResponse;

/** Autocompletar un cliente o una empresa con su DNI o RUC. */
class ConsultaController extends Controller
{
    public function __invoke(string $numero, ConsultaDocumentoServiceInterface $consulta): JsonResponse
    {
        return response()->json(['data' => $consulta->consultar($numero)]);
    }
}
