<?php

namespace App\Services\Implementations;

use App\Enums\EntornoSunat;
use App\Enums\TipoComprobante;
use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use App\Models\Serie;
use App\Repositories\Interfaces\ConfiguracionSunatRepositoryInterface;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use App\Repositories\Interfaces\SerieRepositoryInterface;
use App\Services\Facturacion\CertificadoService;
use App\Services\Interfaces\ConfiguracionSunatServiceInterface;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use InvalidArgumentException;

class ConfiguracionSunatService implements ConfiguracionSunatServiceInterface
{
    public function __construct(
        private readonly ConfiguracionSunatRepositoryInterface $configuraciones,
        private readonly SerieRepositoryInterface $series,
        private readonly EmpresaRepositoryInterface $empresas,
        private readonly CertificadoService $certificados,
    ) {}

    public function obtener(Empresa $empresa): ?ConfiguracionSunat
    {
        return $this->configuraciones->deEmpresa($empresa->id);
    }

    public function guardar(Empresa $empresa, array $data, ?UploadedFile $certificado): array
    {
        $ruc = $this->resolverRuc($empresa, $data['ruc'] ?? null);
        $advertencias = [];

        $campos = Arr::only($data, [
            'razon_social', 'nombre_comercial', 'direccion', 'ubigeo', 'departamento', 'provincia', 'distrito', 'entorno',
        ]);

        // La clave y el usuario solo cambian si se envían.
        foreach (['usuario_sol', 'clave_sol'] as $secreto) {
            if (filled($data[$secreto] ?? null)) {
                $campos[$secreto] = $data[$secreto];
            }
        }

        if ($certificado !== null) {
            [$datosCertificado, $advertencias] = $this->leerCertificado($certificado, $ruc);
            $campos = [...$campos, ...$datosCertificado];
        }

        $configuracion = DB::transaction(function () use ($empresa, $ruc, $campos) {
            if ($empresa->ruc !== $ruc) {
                $this->empresas->update($empresa, ['ruc' => $ruc]);
            }

            $configuracion = $this->configuraciones->guardar($empresa->id, $campos);
            $this->series->asegurarPredeterminadas($empresa->id, $configuracion->entorno);

            return $configuracion;
        });

        return ['configuracion' => $configuracion, 'advertencias' => $advertencias];
    }

    public function series(Empresa $empresa): Collection
    {
        return $this->series->listar($empresa->id, $this->entornoDe($empresa));
    }

    public function guardarSerie(Empresa $empresa, TipoComprobante $tipo, string $serie, int $ultimoNumero): Serie
    {
        $entorno = $this->entornoDe($empresa);
        $existente = $this->series->buscar($empresa->id, $entorno, $serie);

        if ($existente !== null && $existente->tipo_doc !== $tipo) {
            throw ValidationException::withMessages(['serie' => "La serie {$serie} ya se usa para otro tipo de comprobante."]);
        }

        $emitido = $this->series->ultimoNumeroEmitido($empresa->id, $entorno, $serie);

        if ($ultimoNumero < $emitido) {
            throw ValidationException::withMessages([
                'ultimo_numero' => "Ya se emitió el número {$emitido}: no se puede retroceder.",
            ]);
        }

        return $this->series->guardar($empresa->id, $entorno, $tipo, $serie, $ultimoNumero);
    }

    private function entornoDe(Empresa $empresa): EntornoSunat
    {
        return $this->obtener($empresa)?->entorno
            ?? throw ValidationException::withMessages(['configuracion' => 'Primero configura tus datos de SUNAT.']);
    }

    private function resolverRuc(Empresa $empresa, ?string $ruc): string
    {
        if ($empresa->ruc !== null) {
            if ($ruc !== null && $ruc !== $empresa->ruc) {
                throw ValidationException::withMessages([
                    'ruc' => 'El RUC no coincide con el de tu empresa. Pide al administrador que lo corrija.',
                ]);
            }

            return $empresa->ruc;
        }

        if ($ruc === null) {
            throw ValidationException::withMessages(['ruc' => 'El campo RUC es obligatorio.']);
        }

        if (Empresa::where('ruc', $ruc)->whereKeyNot($empresa->id)->exists()) {
            throw ValidationException::withMessages(['ruc' => 'El RUC ya está registrado.']);
        }

        return $ruc;
    }

    /** @return array{0: array<string, mixed>, 1: array<int, string>} */
    private function leerCertificado(UploadedFile $archivo, string $ruc): array
    {
        $pem = trim((string) $archivo->get())."\n";

        try {
            $datos = $this->certificados->inspeccionar($pem);
        } catch (InvalidArgumentException $e) {
            throw ValidationException::withMessages(['certificado' => $e->getMessage()]);
        }

        if ($datos['vencido']) {
            throw ValidationException::withMessages([
                'certificado' => "El certificado venció el {$datos['vigente_hasta']}.",
            ]);
        }

        $advertencias = [];

        if ($datos['rucs'] !== [] && ! in_array($ruc, $datos['rucs'], true)) {
            $advertencias[] = 'El certificado pertenece al RUC '.implode(', ', $datos['rucs'])
                ." y no al RUC {$ruc}. SUNAT rechazará los comprobantes salvo que ese RUC esté autorizado a firmar por usted.";
        }

        return [[
            'certificado' => $pem,
            'certificado_titular' => $datos['titular'],
            'certificado_vence' => $datos['vigente_hasta'],
            'certificado_huella' => $datos['huella_sha256'],
        ], $advertencias];
    }
}
