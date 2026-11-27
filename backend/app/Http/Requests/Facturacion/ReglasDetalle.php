<?php

namespace App\Http\Requests\Facturacion;

use Illuminate\Validation\Rule;

/** Reglas de las líneas, comunes a comprobantes y notas. */
trait ReglasDetalle
{
    /** @return array<string, array<int, mixed>> */
    protected function reglasDetalle(): array
    {
        $gratuitas = config('facturacion.afectaciones_gratuitas');

        return [
            'detalles.*.codigo' => ['nullable', 'string', 'max:30'],
            'detalles.*.descripcion' => ['required', 'string', 'max:250'],
            'detalles.*.unidad' => ['nullable', 'string', 'max:5', 'alpha_num'],
            'detalles.*.cantidad' => ['required', 'numeric', 'min:0.001', 'max:999999'],
            'detalles.*.tipo_igv' => ['nullable', Rule::in(['gravado', 'exonerado', 'inafecto'])],
            // Catálogo 07. Si no se envía se deduce de tipo_igv.
            'detalles.*.afectacion' => ['nullable', Rule::in(['10', '20', '30', ...$gratuitas])],
        ];
    }

    /** El precio (o el valor referencial) depende de si la línea es gratuita. */
    protected function validarPrecios($validator): void
    {
        $validator->after(function ($validator) {
            $gratuitas = config('facturacion.afectaciones_gratuitas');

            foreach ((array) $this->input('detalles', []) as $i => $detalle) {
                $esGratuita = in_array((string) ($detalle['afectacion'] ?? ''), $gratuitas, true);
                $campo = $esGratuita ? 'valor_gratuito' : 'precio';
                $valor = $detalle[$campo] ?? null;

                if (! is_numeric($valor) || (float) $valor <= 0 || (float) $valor > 9999999) {
                    $validator->errors()->add("detalles.{$i}.{$campo}", $esGratuita
                        ? 'Los ítems gratuitos necesitan su valor referencial (valor_gratuito).'
                        : 'Cada ítem necesita un precio mayor que cero.');
                }
            }
        });
    }

    /**
     * validated() solo devuelve lo que tiene reglas: el precio se valida aparte,
     * así que se repone en cada línea.
     *
     * @return array<string, mixed>
     */
    public function datos(): array
    {
        $datos = $this->validated();

        foreach ($datos['detalles'] ?? [] as $i => $linea) {
            $datos['detalles'][$i]['precio'] = $this->input("detalles.{$i}.precio");
            $datos['detalles'][$i]['valor_gratuito'] = $this->input("detalles.{$i}.valor_gratuito");
        }

        return $datos;
    }
}
