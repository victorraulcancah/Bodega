<?php

namespace App\Services\Implementations;

use App\Enums\TipoContacto;
use App\Models\Contacto;
use App\Models\User;
use App\Repositories\Interfaces\ContactoRepositoryInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Validation\ValidationException;

class ContactoService implements ContactoServiceInterface
{
    public function __construct(
        private readonly ContactoRepositoryInterface $contactos,
    ) {}

    public function listar(TipoContacto $tipo, array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->contactos->paginar($tipo, $filtros, $porPagina);
    }

    public function crear(User $usuario, TipoContacto $tipo, array $data): Contacto
    {
        $datos = $this->limpios($data);
        $this->exigirDocumentoLibre($tipo, $datos['documento'] ?? null);

        return $this->contactos->crear([
            ...$datos,
            'empresa_id' => $usuario->empresa_id,
            'tipo' => $tipo,
        ]);
    }

    public function actualizar(Contacto $contacto, array $data): Contacto
    {
        $datos = $this->limpios($data);
        $this->exigirDocumentoLibre($contacto->tipo, $datos['documento'] ?? null, $contacto->id);

        return $this->contactos->actualizar($contacto, $datos);
    }

    public function eliminar(Contacto $contacto): void
    {
        if (! $this->contactos->tieneHistorial($contacto)) {
            $this->contactos->eliminar($contacto);

            return;
        }

        // Su documento queda libre para volver a registrarlo.
        $this->contactos->actualizar($contacto, ['activo' => false, 'documento' => null]);
    }

    public function exigir(TipoContacto $tipo, int $id, string $campo): Contacto
    {
        return $this->contactos->buscar($tipo, $id) ?? throw ValidationException::withMessages([
            $campo => $tipo === TipoContacto::Cliente ? 'Ese cliente no existe.' : 'Ese proveedor no existe.',
        ]);
    }

    public function reconocer(
        User $usuario,
        TipoContacto $tipo,
        string $nombre,
        ?string $documento = null,
        ?string $direccion = null,
    ): Contacto {
        $nombre = trim($nombre);
        $documento = trim((string) $documento) ?: null;
        // "00000000" es "sin documento" en una boleta.
        $documento = $documento === '00000000' ? null : $documento;

        $conocido = $documento === null ? null : $this->contactos->porDocumento($tipo, $documento);
        $conocido ??= $this->contactos->porNombre($tipo, $nombre);

        // Dos personas con el mismo nombre y distinto documento son dos.
        if ($conocido !== null && $documento !== null
            && $conocido->documento !== null && $conocido->documento !== $documento) {
            $conocido = null;
        }

        if ($conocido === null) {
            return $this->contactos->crear([
                'empresa_id' => $usuario->empresa_id,
                'tipo' => $tipo,
                'nombre' => $nombre,
                'documento' => $documento,
                'direccion' => $direccion,
            ]);
        }

        return $this->contactos->actualizar($conocido, array_filter([
            'activo' => true,
            'documento' => $conocido->documento ?? $documento,
            'direccion' => $conocido->direccion ?? $direccion,
        ], fn (mixed $valor) => $valor !== null));
    }

    /** Lo vacío se guarda como nulo. */
    private function limpios(array $data): array
    {
        return array_map(
            fn (mixed $valor) => is_string($valor) ? (trim($valor) === '' ? null : trim($valor)) : $valor,
            $data,
        );
    }

    private function exigirDocumentoLibre(TipoContacto $tipo, ?string $documento, ?int $excepto = null): void
    {
        if ($documento === null) {
            return;
        }

        $otro = $this->contactos->porDocumento($tipo, $documento);

        if ($otro !== null && $otro->id !== $excepto) {
            throw ValidationException::withMessages(['documento' => "Ese documento ya es de {$otro->nombre}."]);
        }
    }
}
