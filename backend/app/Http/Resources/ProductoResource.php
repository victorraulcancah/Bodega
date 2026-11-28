<?php

namespace App\Http\Resources;

use App\Models\Clasificacion;
use App\Models\Presentacion;
use App\Models\Producto;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Producto */
class ProductoResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $nombre = fn (?Clasificacion $c) => $c ? ['id' => $c->id, 'nombre' => $c->nombre] : null;

        return [
            'id' => $this->id,
            'nombre' => $this->nombre,
            'unidad_base' => $this->unidad_base->value,
            'simbolo' => $this->unidad_base->simbolo(),
            'tipo_igv' => $this->tipo_igv,
            'stock' => $this->stock,
            // Los costos solo los ve quien puede ver ganancias o quien compra.
            'costo_promedio' => $request->user()->puede('ganancias.ver', 'compras.crear') ? $this->costo_promedio : null,
            'categoria' => $nombre($this->categoria),
            'subcategoria' => $nombre($this->subcategoria),
            'marca' => $nombre($this->marca),
            'submarca' => $nombre($this->submarca),
            'presentaciones' => $this->presentaciones->map(fn (Presentacion $p) => [
                'id' => $p->id,
                'nombre' => $p->nombre,
                'codigo_sunat' => $p->codigo_sunat,
                'factor' => $p->factor,
                'se_compra' => $p->se_compra,
                'se_vende' => $p->se_vende,
                'precio_venta' => $p->precio_venta,
                'codigo_barras' => $p->codigo_barras,
            ])->values(),
        ];
    }
}
