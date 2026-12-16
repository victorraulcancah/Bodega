<?php

namespace App\Services\Implementations;

use App\Events\ComprobanteActualizado;
use App\Events\DatosActualizados;
use App\Events\EmpresaActualizada;
use App\Events\StockActualizado;
use App\Models\Comprobante;
use App\Models\Empresa;
use App\Services\Interfaces\NotificadorInterface;
use Illuminate\Support\Facades\Log;
use Throwable;

class NotificadorEnVivo implements NotificadorInterface
{
    public function comprobanteActualizado(Comprobante $comprobante): void
    {
        $this->emitir(new ComprobanteActualizado($comprobante));
    }

    public function empresaActualizada(Empresa $empresa): void
    {
        $this->emitir(new EmpresaActualizada($empresa));
    }

    public function datosActualizados(int $empresaId, string $modulo): void
    {
        $this->emitir(new DatosActualizados($empresaId, $modulo));
    }

    public function stockActualizado(int $empresaId, array $productos): void
    {
        $this->emitir(new StockActualizado($empresaId, $productos));
    }

    private function emitir(object $evento): void
    {
        try {
            event($evento);
        } catch (Throwable $e) {
            // Normalmente: el servidor de tiempo real está apagado.
            Log::warning('No se pudo enviar el aviso en vivo', ['error' => $e->getMessage()]);
        }
    }
}
