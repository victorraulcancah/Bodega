<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoContacto;
use App\Models\Anticipo;
use App\Models\Compra;
use App\Models\Contacto;
use App\Models\Deuda;
use App\Models\Venta;
use App\Repositories\Interfaces\ContactoRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class ContactoRepository implements ContactoRepositoryInterface
{
    public function paginar(TipoContacto $tipo, array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->de($tipo)
            ->where('activo', true)
            ->when($filtros['buscar'] ?? null, function (Builder $q, string $texto) {
                $como = '%'.addcslashes($texto, '%_\\').'%';

                $q->where(fn (Builder $w) => $w
                    ->where('nombre', 'like', $como)
                    ->orWhere('documento', 'like', $como)
                    ->orWhere('telefono', 'like', $como));
            })
            ->orderBy('nombre')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function buscar(TipoContacto $tipo, int $id): ?Contacto
    {
        return $this->de($tipo)->find($id);
    }

    public function porDocumento(TipoContacto $tipo, string $documento): ?Contacto
    {
        return $this->de($tipo)->where('documento', $documento)->first();
    }

    public function porNombre(TipoContacto $tipo, string $nombre): ?Contacto
    {
        // La base compara sin distinguir mayúsculas.
        return $this->de($tipo)->where('nombre', $nombre)->orderByDesc('activo')->first();
    }

    public function crear(array $data): Contacto
    {
        return Contacto::create($data);
    }

    public function actualizar(Contacto $contacto, array $data): Contacto
    {
        $contacto->update($data);

        return $contacto;
    }

    public function tieneHistorial(Contacto $contacto): bool
    {
        return Venta::where('cliente_id', $contacto->id)->exists()
            || Anticipo::where('cliente_id', $contacto->id)->exists()
            || Compra::where('proveedor_id', $contacto->id)->exists()
            || Deuda::where('proveedor_id', $contacto->id)->exists();
    }

    public function eliminar(Contacto $contacto): void
    {
        $contacto->delete();
    }

    private function de(TipoContacto $tipo): Builder
    {
        return Contacto::query()->where('tipo', $tipo->value);
    }
}
