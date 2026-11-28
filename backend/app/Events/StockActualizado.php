<?php

namespace App\Events;

use App\Models\Producto;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;

class StockActualizado implements ShouldBroadcastNow
{
    /** @param array<int, Producto> $productos */
    public function __construct(
        public readonly int $empresaId,
        public readonly array $productos,
    ) {}

    public function broadcastOn(): PrivateChannel
    {
        return new PrivateChannel("empresa.{$this->empresaId}");
    }

    public function broadcastAs(): string
    {
        return 'stock.actualizado';
    }

    /**
     * Solo el stock que cambió; el resto se pide a la API.
     *
     * @return array<string, mixed>
     */
    public function broadcastWith(): array
    {
        return [
            // Con compras muy largas se avisa solo que hay que volver a consultar.
            'productos' => count($this->productos) > 50 ? [] : array_map(
                fn (Producto $p) => ['id' => $p->id, 'stock' => $p->stock],
                $this->productos,
            ),
        ];
    }
}
