<?php

namespace Tests\Feature;

use App\Models\Empresa;
use App\Models\User;
use App\Services\Interfaces\PlanServiceInterface;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/** Planes de alquiler: topes por bodega y funciones que cada plan incluye. */
class PlanTest extends TestCase
{
    use RefreshDatabase;

    private function dueno(string $plan): User
    {
        $empresa = Empresa::factory()->conAlquiler(-10, 90)->create(['plan' => $plan]);
        $dueno = User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);
        $this->olvidarSesion()->actingAs($dueno->fresh(), 'api');

        return $dueno;
    }

    private function empleado(string $correo): TestResponse
    {
        static $rol = null;
        $rol = $this->postJson('/api/roles', ['nombre' => 'Cajero '.uniqid(), 'permisos' => ['ventas.ver']])->json('data.id');

        return $this->postJson('/api/usuarios', [
            'name' => 'Pedro', 'email' => $correo, 'password' => 'clave-segura', 'rol_id' => $rol,
        ]);
    }

    private function producto(string $nombre): TestResponse
    {
        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->json('data.id');

        return $this->postJson('/api/productos', [
            'nombre' => $nombre, 'categoria_id' => $categoria, 'unidad_base' => 'unidad',
            'presentaciones' => [['nombre' => 'Unidad', 'factor' => 1, 'precio_venta' => 10, 'se_vende' => true, 'se_compra' => true]],
        ]);
    }

    public function test_los_usuarios_tienen_tope_y_el_dueno_cuenta(): void
    {
        $this->dueno('basico');

        // Básico: 2 usuarios, y el dueño ya ocupa uno.
        $this->empleado('uno@bodega.test')->assertCreated();
        $this->empleado('dos@bodega.test')
            ->assertForbidden()
            ->assertJsonPath('codigo', 'limite_plan')
            ->assertJsonPath('message', 'Tu plan Básico permite hasta 2 usuarios. Pide cambiar de plan para agregar más.');
    }

    public function test_un_usuario_desactivado_libera_su_lugar_y_reactivarlo_lo_vuelve_a_ocupar(): void
    {
        $this->dueno('basico');
        $id = $this->empleado('uno@bodega.test')->assertCreated()->json('data.id');

        $this->putJson("/api/usuarios/{$id}", ['activo' => false])->assertOk();
        $this->empleado('dos@bodega.test')->assertCreated();
        $this->putJson("/api/usuarios/{$id}", ['activo' => true])
            ->assertForbidden()->assertJsonPath('codigo', 'limite_plan');
    }

    public function test_los_productos_tienen_tope(): void
    {
        config()->set('planes.planes.basico.limites.productos', 1);
        $this->dueno('basico');

        $this->producto('Aceite')->assertCreated();
        $this->producto('Arroz')
            ->assertForbidden()
            ->assertJsonPath('codigo', 'limite_plan')
            ->assertSee('hasta 1 productos');
    }

    public function test_cada_bodega_cuenta_lo_suyo(): void
    {
        config()->set('planes.planes.basico.limites.productos', 1);
        $this->dueno('basico');
        $this->producto('Aceite')->assertCreated();

        $this->dueno('basico');
        $this->producto('Arroz')->assertCreated();
    }

    public function test_el_plan_basico_no_trae_compras_ni_credito(): void
    {
        $this->dueno('basico');
        $cliente = $this->postJson('/api/clientes', ['nombre' => 'Ana'])->assertCreated()->json('data.id');

        $me = $this->getJson('/api/auth/me')->assertOk();
        $me->assertJsonPath('data.funciones', []);
        $permisos = $me->json('data.permisos');
        $this->assertContains('ventas.crear', $permisos);
        $this->assertContains('cuentas-por-cobrar.cobrar', $permisos);
        $this->assertNotContains('compras.crear', $permisos);
        $this->assertNotContains('proveedores.crear', $permisos);
        $this->assertNotContains('cuentas-por-pagar.ver', $permisos);

        $this->getJson('/api/compras')->assertForbidden();
        $this->getJson('/api/proveedores')->assertForbidden();
        $this->getJson('/api/cuentas-por-pagar')->assertForbidden();
        $this->getJson("/api/clientes/{$cliente}/estado-de-cuenta")
            ->assertForbidden()->assertJsonPath('codigo', 'plan_sin_funcion');
        $this->postJson("/api/clientes/{$cliente}/anticipos", ['monto' => 10])->assertForbidden();
        // Los fiados sí.
        $this->getJson('/api/cuentas-por-cobrar')->assertOk();
    }

    public function test_los_planes_superiores_traen_todo(): void
    {
        foreach (['bodega', 'minimarket'] as $plan) {
            $this->dueno($plan);
            $this->getJson('/api/auth/me')->assertJsonPath('data.funciones', ['compras', 'credito']);
            $this->getJson('/api/proveedores')->assertOk();
            $this->getJson('/api/compras')->assertOk();
        }
    }

    public function test_el_tope_de_comprobantes_se_avisa_sin_tocar_las_notas(): void
    {
        config()->set('planes.planes.basico.limites.comprobantes_mes', 0);
        $empresa = $this->dueno('basico')->empresa;
        $planes = app(PlanServiceInterface::class);

        $this->assertStringContainsString('Llegaste al tope de 0 comprobantes electrónicos', $planes->tope($empresa, 'comprobantes_mes'));
        $this->assertStringContainsString('nota de venta', $planes->tope($empresa, 'comprobantes_mes'));
    }

    public function test_las_consultas_de_dni_se_cuentan_solo_cuando_se_piden_de_verdad(): void
    {
        config()->set('services.apisperu.token', 'clave-de-prueba');
        config()->set('planes.planes.basico.limites.consultas_mes', 1);
        Http::preventStrayRequests();
        Http::fake(['*' => Http::response([
            'nombres' => 'ANA', 'apellidoPaterno' => 'PRUEBA', 'apellidoMaterno' => 'DEMO',
        ])]);
        $this->dueno('basico');

        $this->getJson('/api/documentos/00000001')->assertOk();
        // Lo ya consultado sale del guardado y no gasta.
        $this->getJson('/api/documentos/00000001')->assertOk();
        // Una nueva ya pasa del tope.
        $this->getJson('/api/documentos/00000002')
            ->assertStatus(422)
            ->assertJsonValidationErrors('numero')
            ->assertSee('Llegaste al tope de 1 consultas de DNI y RUC este mes');

        Http::assertSentCount(1);
        $this->assertSame(1, app(PlanServiceInterface::class)
            ->uso(User::where('rol', 'dueno')->firstOrFail()->empresa)['consultas_mes']);

        // El mes siguiente se renueva.
        $this->travel(32)->days();
        $this->getJson('/api/documentos/00000002')->assertOk();
    }

    public function test_el_plan_de_la_bodega_muestra_lo_que_lleva_usado(): void
    {
        $this->dueno('bodega');
        $this->empleado('uno@bodega.test')->assertCreated();

        $this->getJson('/api/plan')
            ->assertOk()
            ->assertJsonPath('data.codigo', 'bodega')
            ->assertJsonPath('data.nombre', 'Bodega')
            ->assertJsonPath('data.limites.usuarios', 4)
            ->assertJsonPath('data.uso.usuarios', 2)
            ->assertJsonPath('data.uso.productos', 0);
    }

    public function test_el_superadmin_elige_el_plan_y_ve_lo_usado(): void
    {
        $this->actingAs(User::factory()->superAdmin()->create(), 'api');
        $datos = [
            'nombre' => 'Bodega Rosita',
            'dueno' => ['name' => 'Rosa', 'email' => 'rosa@bodega.test', 'password' => 'clave-segura'],
            'suscripcion' => ['meses' => 1, 'monto' => 30],
        ];

        $this->postJson('/api/admin/empresas', [...$datos, 'plan' => 'oro'])
            ->assertStatus(422)->assertJsonValidationErrors('plan');

        $id = $this->postJson('/api/admin/empresas', [...$datos, 'plan' => 'basico'])
            ->assertCreated()
            ->assertJsonPath('data.plan', 'basico')
            ->assertJsonPath('data.plan_nombre', 'Básico')
            ->json('data.id');

        $this->getJson("/api/admin/empresas/{$id}")
            ->assertJsonPath('data.uso_plan.limites.usuarios', 2)
            ->assertJsonPath('data.uso_plan.uso.usuarios', 1);

        $this->putJson("/api/admin/empresas/{$id}", ['nombre' => 'Bodega Rosita', 'plan' => 'bodega'])
            ->assertOk()->assertJsonPath('data.plan', 'bodega');

        // Sin elegir, lo que ya había (o el predeterminado) se queda.
        $this->putJson("/api/admin/empresas/{$id}", ['nombre' => 'Bodega Rosita'])
            ->assertOk()->assertJsonPath('data.plan', 'bodega');
    }

    public function test_el_superadmin_no_tiene_plan(): void
    {
        $this->actingAs(User::factory()->superAdmin()->create(), 'api');

        $this->getJson('/api/plan')->assertNotFound();
        $this->getJson('/api/auth/me')->assertOk()->assertJsonPath('data.funciones', []);
    }
}
