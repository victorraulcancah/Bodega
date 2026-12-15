<?php

namespace App\Services\Implementations;

use App\Enums\EntornoSunat;
use App\Exceptions\AccesoDenegadoException;
use App\Models\Comprobante;
use App\Models\Empresa;
use App\Models\Producto;
use App\Models\User;
use App\Services\Interfaces\PlanServiceInterface;
use App\Support\Planes;
use Illuminate\Support\Facades\DB;

class PlanService implements PlanServiceInterface
{
    private const CONSULTAS = 'consultas';

    public function uso(Empresa $empresa): array
    {
        return [
            'usuarios' => User::where('empresa_id', $empresa->id)->where('activo', true)->count(),
            'productos' => Producto::withoutGlobalScopes()
                ->where('empresa_id', $empresa->id)->where('activo', true)->count(),
            'comprobantes_mes' => $this->comprobantesDelMes($empresa),
            'consultas_mes' => $this->consultasDelMes($empresa),
        ];
    }

    public function resumen(Empresa $empresa): array
    {
        $plan = Planes::de($empresa);

        return [
            'codigo' => array_key_exists($empresa->plan, config('planes.planes'))
                ? $empresa->plan
                : config('planes.predeterminado'),
            'nombre' => $plan['nombre'],
            'precio' => $plan['precio'],
            'funciones' => $plan['funciones'],
            'limites' => $plan['limites'],
            'uso' => $this->uso($empresa),
        ];
    }

    public function tope(Empresa $empresa, string $clave): ?string
    {
        $limite = Planes::limite($empresa, $clave);

        if ($this->usoDe($empresa, $clave) < $limite) {
            return null;
        }

        $plan = Planes::de($empresa)['nombre'];
        $que = config("planes.nombres.{$clave}");

        return match ($clave) {
            'comprobantes_mes' => "Llegaste al tope de {$limite} {$que} de tu plan {$plan}. "
                .'Se renueva el mes que viene; mientras tanto puedes seguir vendiendo con nota de venta.',
            'consultas_mes' => "Llegaste al tope de {$limite} {$que} de tu plan {$plan}. Escribe los datos a mano.",
            default => "Tu plan {$plan} permite hasta {$limite} {$que}. Pide cambiar de plan para agregar más.",
        };
    }

    public function exigir(Empresa $empresa, string $clave): void
    {
        if ($mensaje = $this->tope($empresa, $clave)) {
            throw new AccesoDenegadoException('limite_plan', $mensaje);
        }
    }

    public function registrarConsulta(Empresa $empresa): void
    {
        $ahora = now();

        DB::table('usos_plan')->upsert(
            [[
                'empresa_id' => $empresa->id,
                'clave' => self::CONSULTAS,
                'periodo' => $ahora->format('Y-m'),
                'cantidad' => 1,
                'created_at' => $ahora,
                'updated_at' => $ahora,
            ]],
            ['empresa_id', 'clave', 'periodo'],
            ['cantidad' => DB::raw('cantidad + 1'), 'updated_at' => $ahora],
        );
    }

    private function usoDe(Empresa $empresa, string $clave): int
    {
        return match ($clave) {
            'usuarios' => User::where('empresa_id', $empresa->id)->where('activo', true)->count(),
            'productos' => Producto::withoutGlobalScopes()
                ->where('empresa_id', $empresa->id)->where('activo', true)->count(),
            'comprobantes_mes' => $this->comprobantesDelMes($empresa),
            'consultas_mes' => $this->consultasDelMes($empresa),
        };
    }

    /** Boletas y facturas en producción: las notas que corrigen no cuentan. */
    private function comprobantesDelMes(Empresa $empresa): int
    {
        return Comprobante::withoutGlobalScopes()
            ->where('empresa_id', $empresa->id)
            ->where('entorno', EntornoSunat::Produccion)
            ->whereNull('afectado_id')
            ->where('created_at', '>=', now()->startOfMonth())
            ->count();
    }

    private function consultasDelMes(Empresa $empresa): int
    {
        return (int) DB::table('usos_plan')
            ->where('empresa_id', $empresa->id)
            ->where('clave', self::CONSULTAS)
            ->where('periodo', now()->format('Y-m'))
            ->value('cantidad');
    }
}
