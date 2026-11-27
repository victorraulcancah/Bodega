<?php

namespace App\Events;

use App\Models\Comprobante;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;

class ComprobanteActualizado implements ShouldBroadcastNow
{
    public function __construct(public readonly Comprobante $comprobante) {}

    public function broadcastOn(): PrivateChannel
    {
        return new PrivateChannel("empresa.{$this->comprobante->empresa_id}");
    }

    public function broadcastAs(): string
    {
        return 'comprobante.actualizado';
    }

    /**
     * Solo lo necesario para refrescar la lista; el resto se pide a la API.
     *
     * @return array<string, mixed>
     */
    public function broadcastWith(): array
    {
        return [
            'id' => $this->comprobante->id,
            'tipo' => $this->comprobante->tipo_doc->clave(),
            'numero_completo' => $this->comprobante->numeroCompleto(),
            'total' => $this->comprobante->total,
            'estado' => $this->comprobante->estado->value,
            'mensaje' => $this->comprobante->sunat_mensaje,
        ];
    }
}
