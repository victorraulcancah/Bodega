<?php

namespace App\Services\Implementations;

use App\Enums\TipoPago;
use App\Models\MedioPago;
use App\Models\User;
use App\Repositories\Interfaces\MedioPagoRepositoryInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Support\Arr;
use Illuminate\Validation\ValidationException;

class MedioPagoService implements MedioPagoServiceInterface
{
    public function __construct(
        private readonly MedioPagoRepositoryInterface $medios,
    ) {}

    public function listar(User $usuario, bool $soloActivos): Collection
    {
        $this->medios->asegurarPredeterminados($usuario->empresa_id);

        return $this->medios->listar($usuario->empresa_id, $soloActivos);
    }

    public function crear(User $usuario, array $data): MedioPago
    {
        $this->medios->asegurarPredeterminados($usuario->empresa_id);
        $nombre = trim($data['nombre']);
        $this->exigirNombreLibre($usuario->empresa_id, $nombre);

        return $this->medios->crear([
            'empresa_id' => $usuario->empresa_id,
            'nombre' => $nombre,
            'tipo' => TipoPago::from($data['tipo']),
            'detalle' => $data['detalle'] ?? null,
        ]);
    }

    public function actualizar(MedioPago $medio, array $data): MedioPago
    {
        $cambios = Arr::only($data, ['nombre', 'detalle', 'activo']);

        if (isset($cambios['nombre'])) {
            $cambios['nombre'] = trim($cambios['nombre']);
            $this->exigirNombreLibre($medio->empresa_id, $cambios['nombre'], $medio->id);
        }

        $seApaga = array_key_exists('activo', $cambios) && ! $cambios['activo'];

        // Sin efectivo no habría con qué cobrar en la caja.
        if ($seApaga && $medio->tipo === TipoPago::Efectivo && ! $this->medios->hayOtroActivo($medio, TipoPago::Efectivo)) {
            throw ValidationException::withMessages([
                'activo' => 'Deja al menos un medio de pago en efectivo.',
            ]);
        }

        return $this->medios->actualizar($medio, $cambios);
    }

    public function eliminar(MedioPago $medio): void
    {
        if ($this->medios->enUso($medio)) {
            throw ValidationException::withMessages(['medio' => 'Ya se usó para cobrar: apágalo en su lugar.']);
        }

        if ($medio->tipo === TipoPago::Efectivo && ! $this->medios->hayOtroActivo($medio, TipoPago::Efectivo)) {
            throw ValidationException::withMessages(['medio' => 'Deja al menos un medio de pago en efectivo.']);
        }

        $this->medios->eliminar($medio);
    }

    public function paraCobrar(User $usuario, int $id): MedioPago
    {
        $this->medios->asegurarPredeterminados($usuario->empresa_id);
        $medio = $this->medios->buscar($usuario->empresa_id, $id);

        if ($medio === null || ! $medio->activo) {
            throw ValidationException::withMessages([
                'medio_pago_id' => 'Ese medio de pago no está disponible.',
            ]);
        }

        return $medio;
    }

    private function exigirNombreLibre(int $empresaId, string $nombre, ?int $excepto = null): void
    {
        if ($this->medios->existeNombre($empresaId, $nombre, $excepto)) {
            throw ValidationException::withMessages(['nombre' => 'Ya existe un medio de pago con ese nombre.']);
        }
    }
}
