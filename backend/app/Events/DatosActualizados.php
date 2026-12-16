<?php

namespace App\Events;

use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;

/** Avisa que algo cambió en un módulo de la bodega; la app vuelve a pedir lo que muestra. */
class DatosActualizados implements ShouldBroadcastNow
{
    public function __construct(
        public readonly int $empresaId,
        public readonly string $modulo,
    ) {}

    public function broadcastOn(): PrivateChannel
    {
        return new PrivateChannel("empresa.{$this->empresaId}");
    }

    public function broadcastAs(): string
    {
        return 'datos.actualizados';
    }

    /** @return array<string, mixed> */
    public function broadcastWith(): array
    {
        // Solo el nombre del módulo: los datos se piden a la API, que revisa los permisos.
        return ['modulo' => $this->modulo];
    }
}
