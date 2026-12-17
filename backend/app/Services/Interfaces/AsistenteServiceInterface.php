<?php

namespace App\Services\Interfaces;

use App\Models\User;

/** El asistente de la app: contesta con reglas y con los datos de la bodega, sin IA. */
interface AsistenteServiceInterface
{
    /**
     * @param  string  $pregunta  Vacía: el saludo con lo que se puede preguntar.
     * @param  string  $anterior  Lo último que contestó, por si esta es la respuesta a algo que preguntó.
     * @param  string  $pantalla  El módulo en el que está la persona.
     * @return array{texto: string, sugerencias: string[], ir: ?string, muestrame: ?string}
     */
    public function responder(User $usuario, string $pregunta, string $anterior, string $pantalla): array;
}
