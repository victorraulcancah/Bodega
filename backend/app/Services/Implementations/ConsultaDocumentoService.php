<?php

namespace App\Services\Implementations;

use App\Services\Interfaces\ConsultaDocumentoServiceInterface;
use App\Services\Interfaces\PlanServiceInterface;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;
use Throwable;

/**
 * Consulta RUC y DNI en apisperu.com. La clave vive solo en el servidor, y lo
 * encontrado se guarda para no gastar dos consultas por el mismo cliente.
 */
class ConsultaDocumentoService implements ConsultaDocumentoServiceInterface
{
    /** Un RUC puede cambiar de estado; un nombre casi nunca cambia. */
    private const DIAS = ['ruc' => 7, 'dni' => 90];

    public function __construct(private readonly PlanServiceInterface $planes) {}

    public function consultar(string $numero): array
    {
        $tipo = match (1) {
            preg_match('/^\d{11}$/', $numero) => 'ruc',
            preg_match('/^\d{8}$/', $numero) => 'dni',
            default => $this->fallar('Escribe un DNI de 8 dígitos o un RUC de 11.'),
        };

        $guardado = Cache::get("documento:{$numero}");
        if ($guardado !== null) {
            return $guardado;
        }

        // Cada consulta nueva gasta de la cuenta del servidor: se descuenta del plan de la bodega.
        $empresa = Auth::user()?->empresa;
        if ($empresa !== null && ($tope = $this->planes->tope($empresa, 'consultas_mes'))) {
            $this->fallar($tope);
        }

        $datos = $this->pedir($tipo, $numero);
        Cache::put("documento:{$numero}", $datos, now()->addDays(self::DIAS[$tipo]));
        if ($empresa !== null) {
            $this->planes->registrarConsulta($empresa);
        }

        return $datos;
    }

    private function pedir(string $tipo, string $numero): array
    {
        $clave = config('services.apisperu.token');
        if (blank($clave)) {
            $this->fallar('La consulta de RUC y DNI no está configurada en el servidor.');
        }

        try {
            $respuesta = Http::acceptJson()
                ->timeout(10)
                ->get(config('services.apisperu.url')."/{$tipo}/{$numero}", ['token' => $clave]);
        } catch (Throwable) {
            // El error trae la dirección con la clave: no se registra.
            $respuesta = null;
        }

        if (! $respuesta?->successful()) {
            Log::warning('La consulta de documentos no respondió', ['estado' => $respuesta?->status()]);
            $this->fallar('La consulta no está disponible ahora. Escribe los datos a mano.');
        }

        $nombre = $this->texto($tipo === 'ruc'
            ? $respuesta->json('razonSocial')
            : implode(' ', array_filter([
                $respuesta->json('nombres'),
                $respuesta->json('apellidoPaterno'),
                $respuesta->json('apellidoMaterno'),
            ])));

        if ($nombre === null) {
            $this->fallar('No se encontraron datos de ese número.');
        }

        return [
            'tipo' => strtoupper($tipo),
            'numero' => $numero,
            'nombre' => $nombre,
            'nombre_comercial' => $this->texto($respuesta->json('nombreComercial')),
            'direccion' => $this->texto($respuesta->json('direccion')),
            'estado' => $this->texto($respuesta->json('estado')),
            'condicion' => $this->texto($respuesta->json('condicion')),
            'ubigeo' => $this->texto($respuesta->json('ubigeo')),
            'departamento' => $this->texto($respuesta->json('departamento')),
            'provincia' => $this->texto($respuesta->json('provincia')),
            'distrito' => $this->texto($respuesta->json('distrito')),
        ];
    }

    /** SUNAT deja un guion en lo que no tiene. */
    private function texto(mixed $valor): ?string
    {
        $texto = trim((string) $valor);

        return $texto === '' || $texto === '-' ? null : $texto;
    }

    /** Como error del campo: así la app y el panel muestran el mensaje tal cual. */
    private function fallar(string $mensaje): never
    {
        throw ValidationException::withMessages(['numero' => $mensaje]);
    }
}
