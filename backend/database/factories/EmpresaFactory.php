<?php

namespace Database\Factories;

use App\Models\Empresa;
use Illuminate\Database\Eloquent\Factories\Factory;

/**
 * @extends Factory<Empresa>
 */
class EmpresaFactory extends Factory
{
    /** @return array<string, mixed> */
    public function definition(): array
    {
        return [
            'nombre' => 'Bodega '.fake()->unique()->lastName(),
            'ruc' => fake()->unique()->numerify('20#########'),
            'telefono' => fake()->numerify('9########'),
            'direccion' => fake()->streetAddress(),
        ];
    }

    /** Con un periodo de alquiler; las fechas son relativas a hoy. */
    public function conAlquiler(int $desde = -10, int $hasta = 30): static
    {
        return $this->afterCreating(fn (Empresa $empresa) => $empresa->suscripciones()->create([
            'fecha_inicio' => today()->addDays($desde)->toDateString(),
            'fecha_fin' => today()->addDays($hasta)->toDateString(),
            'monto' => 50,
        ]));
    }
}
