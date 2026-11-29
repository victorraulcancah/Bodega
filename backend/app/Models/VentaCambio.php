<?php

namespace App\Models;

use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Una corrección de una venta ya cobrada: quién la hizo y cómo estaba antes. */
#[Fillable(['empresa_id', 'venta_id', 'usuario_id', 'antes', 'referencia_externa', 'fecha'])]
class VentaCambio extends Model
{
    use PerteneceAEmpresa;

    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'antes' => 'array',
            'fecha' => 'datetime',
        ];
    }

    public function usuario(): BelongsTo
    {
        return $this->belongsTo(User::class, 'usuario_id');
    }
}
