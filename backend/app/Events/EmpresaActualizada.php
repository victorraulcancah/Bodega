<?php

namespace App\Events;

use App\Models\Empresa;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;

/** Avisa a la app que la suspendieron, activaron o renovaron. */
class EmpresaActualizada implements ShouldBroadcastNow
{
    public function __construct(public readonly Empresa $empresa) {}

    public function broadcastOn(): PrivateChannel
    {
        return new PrivateChannel("empresa.{$this->empresa->id}");
    }

    public function broadcastAs(): string
    {
        return 'empresa.actualizada';
    }

    /** @return array<string, mixed> */
    public function broadcastWith(): array
    {
        // La app debe consultar GET /api/auth/me para conocer su situación.
        return ['id' => $this->empresa->id, 'estado' => $this->empresa->estado->value];
    }
}
