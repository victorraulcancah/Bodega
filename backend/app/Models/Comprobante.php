<?php

namespace App\Models;

use App\Enums\EntornoSunat;
use App\Enums\EstadoSunat;
use App\Enums\TipoComprobante;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'empresa_id', 'usuario_id', 'venta_id', 'entorno', 'tipo_doc', 'serie', 'numero', 'fecha_emision', 'moneda',
    'cliente_tipo_doc', 'cliente_num_doc', 'cliente_nombre', 'cliente_direccion',
    'op_gravadas', 'op_exoneradas', 'op_inafectas', 'op_gratuitas', 'igv_gratuitas', 'igv', 'total',
    'forma_pago', 'cuotas', 'afectado_id', 'motivo_codigo', 'motivo_descripcion', 'referencia_externa',
    'nombre_archivo', 'hash', 'xml', 'estado', 'sunat_codigo', 'sunat_mensaje', 'sunat_notas', 'cdr', 'enviado_at',
])]
class Comprobante extends Model
{
    use PerteneceAEmpresa;

    protected $attributes = [
        'estado' => 'pendiente',
    ];

    protected function casts(): array
    {
        return [
            'entorno' => EntornoSunat::class,
            'tipo_doc' => TipoComprobante::class,
            'estado' => EstadoSunat::class,
            'numero' => 'integer',
            'fecha_emision' => 'datetime',
            'op_gravadas' => 'float',
            'op_exoneradas' => 'float',
            'op_inafectas' => 'float',
            'op_gratuitas' => 'float',
            'igv_gratuitas' => 'float',
            'igv' => 'float',
            'total' => 'float',
            'cuotas' => 'array',
            'sunat_notas' => 'array',
            'enviado_at' => 'datetime',
        ];
    }

    public function detalles(): HasMany
    {
        return $this->hasMany(ComprobanteDetalle::class);
    }

    /** El comprobante que modifica esta nota. */
    public function afectado(): BelongsTo
    {
        return $this->belongsTo(self::class, 'afectado_id');
    }

    /** Las notas de crédito emitidas sobre él, de la más vieja a la última. */
    public function notasCredito(): HasMany
    {
        return $this->hasMany(self::class, 'afectado_id')
            ->where('tipo_doc', TipoComprobante::NotaCredito->value)
            // Solo lo que se lista: el XML y el CDR pesan.
            ->select(['id', 'empresa_id', 'afectado_id', 'tipo_doc', 'serie', 'numero', 'estado', 'sunat_mensaje'])
            ->orderBy('id');
    }

    /** "B001-25" */
    public function numeroCompleto(): string
    {
        return "{$this->serie}-{$this->numero}";
    }
}
