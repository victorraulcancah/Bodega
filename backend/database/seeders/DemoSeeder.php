<?php

namespace Database\Seeders;

use App\Enums\Rol;
use App\Models\Empresa;
use App\Models\RolBodega;
use App\Models\User;
use App\Services\Interfaces\CatalogoServiceInterface;
use App\Services\Interfaces\CompraServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\VentaServiceInterface;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

/**
 * Una bodega de prueba con dueño, vendedor y tres productos para desarrollar la
 * app. No va en `db:seed`: se pide con --class=DemoSeeder y nunca en producción.
 */
class DemoSeeder extends Seeder
{
    public function run(
        CatalogoServiceInterface $catalogo,
        CompraServiceInterface $compras,
        VentaServiceInterface $ventas,
    ): void {
        if (app()->isProduction()) {
            $this->command?->error('La bodega de prueba no se crea en producción.');

            return;
        }

        $password = config('demo.password');

        if (blank($password)) {
            $this->command?->warn('Define DEMO_PASSWORD (o SUPERADMIN_PASSWORD) en el .env.');

            return;
        }

        if (User::where('email', config('demo.dueno'))->exists()) {
            $this->asignarRol();
            $this->command?->info('La bodega de prueba ya existe.');

            return;
        }

        DB::transaction(function () use ($catalogo, $compras, $ventas, $password) {
            $empresa = Empresa::create(['nombre' => 'Bodega de prueba']);
            $empresa->suscripciones()->create([
                'fecha_inicio' => today()->toDateString(),
                'fecha_fin' => today()->addYear()->toDateString(),
                'monto' => 0,
            ]);

            $usuario = fn (string $nombre, string $email, Rol $rol) => $empresa->usuarios()->create([
                'name' => $nombre, 'email' => $email, 'password' => $password, 'rol' => $rol,
            ]);
            $dueno = $usuario('Dueño de prueba', config('demo.dueno'), Rol::Dueno);
            $usuario('Vendedor de prueba', config('demo.vendedor'), Rol::Vendedor);

            // Todo lo que sigue queda a nombre de esta bodega.
            Auth::setUser($dueno);

            $this->sembrar($dueno, $catalogo, $compras, $ventas);
        });

        $this->asignarRol();
        $this->command?->info('Bodega de prueba creada: '.config('demo.dueno').' y '.config('demo.vendedor').'.');
    }

    /** El vendedor de prueba usa un rol, para verlo en "Roles y accesos". */
    private function asignarRol(): void
    {
        $vendedor = User::where('email', config('demo.vendedor'))->first();

        if ($vendedor === null || $vendedor->rol_id !== null) {
            return;
        }

        $rol = RolBodega::firstOrCreate(
            ['empresa_id' => $vendedor->empresa_id, 'nombre' => 'Vendedor'],
            ['permisos' => config('permisos.sin_rol')],
        );
        $vendedor->update(['rol_id' => $rol->id]);
    }

    private function sembrar(
        User $dueno,
        CatalogoServiceInterface $catalogo,
        CompraServiceInterface $compras,
        VentaServiceInterface $ventas,
    ): void {
        $clasificar = fn (string $tipo, string $nombre, ?int $padre = null) => $catalogo
            ->crearClasificacion($dueno, ['tipo' => $tipo, 'nombre' => $nombre, 'padre_id' => $padre])->id;

        $abarrotes = $clasificar('categoria', 'Abarrotes');
        $arroz = $clasificar('categoria', 'Arroz', $abarrotes);
        $clasificar('categoria', 'Azúcar', $abarrotes);
        $galletas = $clasificar('categoria', 'Galletas');
        $saladas = $clasificar('categoria', 'Saladas', $galletas);
        $costeno = $clasificar('marca', 'Costeño');
        $extra = $clasificar('marca', 'Extra', $costeno);
        $sanJorge = $clasificar('marca', 'San Jorge');
        $soda = $clasificar('marca', 'Soda', $sanJorge);

        $presentacion = fn (string $nombre, float $factor, float $precio, bool $compra = false, ?string $codigo = null, ?string $sunat = null) => [
            'nombre' => $nombre, 'factor' => $factor, 'precio_venta' => $precio, 'se_vende' => true,
            'se_compra' => $compra, 'codigo_barras' => $codigo, 'codigo_sunat' => $sunat,
        ];

        $producto = fn (string $nombre, string $unidad, array $clasificacion, array $presentaciones) => $catalogo
            ->crearProducto($dueno, [
                'nombre' => $nombre, 'unidad_base' => $unidad, ...$clasificacion,
                'presentaciones' => $presentaciones,
            ]);

        $deArroz = [
            'categoria_id' => $abarrotes, 'subcategoria_id' => $arroz,
            'marca_id' => $costeno, 'submarca_id' => $extra,
        ];

        // 1. A granel: se compra por saco y se vende por kilo o fracciones.
        $granel = $producto('Arroz Costeño a granel', 'kilogramo', $deArroz, [
            $presentacion('Kilo', 1, 4.2),
            $presentacion('¼ kg', 0.25, 1.2),
            $presentacion('½ kg', 0.5, 2.2),
            $presentacion('Arroba 11.5 kg', 11.5, 45, true),
            $presentacion('½ quintal 23 kg', 23, 88, true),
            $presentacion('Quintal 46 kg', 46, 172, true),
            $presentacion('Saco 50 kg', 50, 185, true, sunat: 'SA'),
        ]);

        // 2. Ya empaquetado: se compra por fardo y se vende por bolsa.
        $bolsa = $producto('Arroz Costeño Extra bolsa 5 kg', 'unidad', $deArroz, [
            $presentacion('Unidad', 1, 24.9, codigo: '7750000000014'),
            $presentacion('Fardo x 10', 10, 235, true, '7750000000021', 'BE'),
        ]);

        // 3. Galletas: por paquete, six pack o caja.
        $galleta = $producto('Galleta Soda San Jorge', 'unidad', [
            'categoria_id' => $galletas, 'subcategoria_id' => $saladas,
            'marca_id' => $sanJorge, 'submarca_id' => $soda,
        ], [
            $presentacion('Unidad', 1, 0.8, codigo: '7750000000038'),
            $presentacion('Six pack', 6, 4.5, sunat: 'PK'),
            $presentacion('Caja x 48', 48, 34, true, '7750000000045', 'BX'),
        ]);

        $id = fn ($p, string $nombre) => $p->presentaciones->firstWhere('nombre', $nombre)->id;

        $compras->registrar($dueno, ['lineas' => [
            ['presentacion_id' => $id($granel, 'Saco 50 kg'), 'cantidad' => 3, 'costo_unitario' => 165],
            ['presentacion_id' => $id($bolsa, 'Fardo x 10'), 'cantidad' => 4, 'costo_unitario' => 220],
            ['presentacion_id' => $id($galleta, 'Caja x 48'), 'cantidad' => 5, 'costo_unitario' => 27],
        ]]);

        $yape = app(MedioPagoServiceInterface::class)->listar($dueno, true)->firstWhere('nombre', 'Yape');

        $ventas->registrar($dueno, ['medio_pago_id' => $yape->id, 'lineas' => [
            ['presentacion_id' => $id($granel, 'Kilo'), 'cantidad' => 12.5],
            ['presentacion_id' => $id($bolsa, 'Unidad'), 'cantidad' => 3],
            ['presentacion_id' => $id($galleta, 'Six pack'), 'cantidad' => 4],
        ]]);
    }
}
