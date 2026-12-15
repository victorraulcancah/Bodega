<?php

namespace App\Http\Requests\Facturacion;

use App\Enums\EntornoSunat;
use App\Services\Facturacion\CertificadoService;
use App\Services\Interfaces\ConfiguracionSunatServiceInterface;
use App\Support\Ubigeos;
use Closure;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class GuardarConfiguracionRequest extends FormRequest
{
    /** Del distrito elegido salen los tres nombres: no se escriben a mano. */
    protected function prepareForValidation(): void
    {
        $lugar = Ubigeos::de($this->input('ubigeo'));
        if ($lugar) {
            $this->merge([
                'departamento' => $lugar['departamento'],
                'provincia' => $lugar['provincia'],
                'distrito' => $lugar['distrito'],
            ]);
        }
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        // La primera vez todo es obligatorio; después las credenciales y el
        // certificado solo se envían si cambian.
        $nueva = app(ConfiguracionSunatServiceInterface::class)->obtener($this->user()->empresa) === null;
        $secreto = $nueva ? 'required' : 'nullable';

        return [
            'ruc' => ['nullable', 'digits:11'],
            'razon_social' => ['required', 'string', 'max:150'],
            'nombre_comercial' => ['nullable', 'string', 'max:150'],
            'direccion' => ['required', 'string', 'max:255'],
            'ubigeo' => ['required', 'digits:6', function (string $campo, mixed $valor, Closure $fallar) {
                if (Ubigeos::de((string) $valor) === null) {
                    $fallar('Elige el distrito de la lista.');
                }
            }],
            'departamento' => ['required', 'string', 'max:60'],
            'provincia' => ['required', 'string', 'max:60'],
            'distrito' => ['required', 'string', 'max:60'],
            'usuario_sol' => [$secreto, 'string', 'max:20'],
            'clave_sol' => [$secreto, 'string', 'max:50'],
            'certificado' => [$secreto, 'file', 'max:'.CertificadoService::TAMANO_MAXIMO_KB],
            'entorno' => ['required', Rule::enum(EntornoSunat::class)],
        ];
    }
}
