<?php

namespace App\Exceptions;

use Exception;
use Illuminate\Http\JsonResponse;

class AccesoDenegadoException extends Exception
{
    /** @param string $codigo identificador estable para que las apps reaccionen */
    public function __construct(
        public readonly string $codigo,
        string $message,
    ) {
        parent::__construct($message);
    }

    public function render(): JsonResponse
    {
        return response()->json([
            'message' => $this->getMessage(),
            'codigo' => $this->codigo,
        ], 403);
    }

    /** Es una respuesta esperada, no un error que deba registrarse. */
    public function report(): bool
    {
        return true;
    }
}
