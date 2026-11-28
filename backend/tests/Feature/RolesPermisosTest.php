<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\RolBodega;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class RolesPermisosTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->dueno = $this->nuevoDueno();
        $this->como($this->dueno);
    }

    public function test_el_dueno_tiene_todos_los_permisos(): void
    {
        $this->getJson('/api/auth/me')
            ->assertOk()
            ->assertJsonPath('data.rol', 'dueno')
            ->assertJsonPath('data.rol_nombre', 'Dueño');

        $this->assertContains('compras.crear', $this->getJson('/api/auth/me')->json('data.permisos'));
        $this->getJson('/api/permisos')->assertOk()->assertJsonPath('data.1.modulo', 'ventas');
    }

    public function test_el_dueno_crea_un_rol_y_un_usuario_que_solo_puede_eso(): void
    {
        // Pedir "crear" incluye poder ver el módulo.
        $rol = $this->postJson('/api/roles', ['nombre' => 'Almacenero', 'permisos' => ['compras.crear', 'productos.ver']])
            ->assertCreated()
            ->assertJsonPath('data.permisos', ['compras.ver', 'compras.crear', 'productos.ver'])
            ->json('data.id');

        $this->postJson('/api/usuarios', [
            'name' => 'Pedro', 'email' => 'Pedro@Bodega.test', 'password' => 'clave-segura', 'rol_id' => $rol,
        ])->assertCreated()
            ->assertJsonPath('data.email', 'pedro@bodega.test')
            ->assertJsonPath('data.rol_nombre', 'Almacenero')
            ->assertJsonPath('data.activo', true);

        $this->getJson('/api/usuarios')->assertJsonCount(2, 'data')->assertJsonPath('data.0.es_dueno', true);
        $this->getJson('/api/roles')->assertJsonPath('data.0.usuarios', 1);

        $token = $this->olvidarSesion()
            ->postJson('/api/auth/login', ['email' => 'pedro@bodega.test', 'password' => 'clave-segura'])
            ->assertOk()
            ->assertJsonPath('usuario.permisos', ['compras.ver', 'compras.crear', 'productos.ver'])
            ->json('token');

        $this->conToken($token)->getJson('/api/productos')->assertOk();
        $this->conToken($token)->getJson('/api/compras')->assertOk();
        $this->conToken($token)->getJson('/api/ventas')->assertForbidden();
        $this->conToken($token)->postJson('/api/ventas', [])->assertForbidden();
        $this->conToken($token)->postJson('/api/productos', [])->assertForbidden();
        // Los roles y usuarios solo los maneja el dueño.
        $this->conToken($token)->getJson('/api/roles')->assertForbidden();
        $this->conToken($token)->getJson('/api/usuarios')->assertForbidden();
        $this->conToken($token)->postJson('/api/roles', [])->assertForbidden();
    }

    public function test_cambiar_el_rol_cambia_lo_que_puede_al_instante(): void
    {
        $rol = $this->rol(['ventas.ver']);
        $empleado = $this->empleado($rol);

        $this->como($empleado)->getJson('/api/ventas')->assertOk();
        $this->como($empleado)->getJson('/api/compras')->assertForbidden();

        $this->como($this->dueno)
            ->putJson("/api/roles/{$rol->id}", ['nombre' => 'Contador', 'permisos' => ['compras.ver']])
            ->assertOk();

        $this->como($empleado)->getJson('/api/ventas')->assertForbidden();
        $this->como($empleado)->getJson('/api/compras')->assertOk();
    }

    public function test_los_costos_y_ganancias_se_ocultan_sin_permiso(): void
    {
        [$producto, $unidad] = $this->productoConStock();
        $vendedor = $this->empleado($this->rol(['ventas.crear', 'productos.ver']));

        $this->como($vendedor)->getJson("/api/productos/{$producto}")
            ->assertJsonPath('data.costo_promedio', null);

        $venta = ['medio_pago_id' => $this->yape(), 'lineas' => [['presentacion_id' => $unidad, 'cantidad' => 1]]];
        $this->como($vendedor)->postJson('/api/ventas/cotizar', $venta)
            ->assertJsonPath('data.ganancia', null)
            ->assertJsonPath('data.lineas.0.costo_promedio', null)
            ->assertJsonPath('data.lineas.0.ganancia', null);
        $this->como($vendedor)->postJson('/api/ventas', $venta)
            ->assertCreated()
            ->assertJsonPath('data.ganancia', null)
            ->assertJsonPath('data.lineas.0.ganancia', null);

        $this->como($this->dueno)->getJson('/api/ventas')->assertJsonPath('resumen.ganancia', 0.5);
    }

    public function test_cambiar_el_precio_necesita_permiso(): void
    {
        [, $unidad] = $this->productoConStock();
        $venta = ['medio_pago_id' => $this->yape(), 'lineas' => [['presentacion_id' => $unidad, 'cantidad' => 1, 'precio' => 0.8]]];

        $sinPermiso = $this->empleado($this->rol(['ventas.crear'], 'Cajero'));
        $this->como($sinPermiso)->postJson('/api/ventas', $venta)->assertJsonValidationErrors(['lineas.0']);
        // Enviar el mismo precio de lista no es cambiarlo.
        $venta['lineas'][0]['precio'] = 1;
        $this->como($sinPermiso)->postJson('/api/ventas', $venta)->assertCreated();

        $venta['lineas'][0]['precio'] = 0.8;
        $conPermiso = $this->empleado($this->rol(['ventas.rebajar', 'ventas.crear'], 'Encargado'));
        $this->como($conPermiso)->postJson('/api/ventas', $venta)->assertCreated()->assertJsonPath('data.total', 0.8);
    }

    public function test_un_usuario_desactivado_ya_no_entra(): void
    {
        $empleado = $this->empleado($this->rol(['ventas.ver']));

        $this->putJson("/api/usuarios/{$empleado->id}", ['activo' => false])->assertOk();

        $this->como($empleado)->getJson('/api/ventas')
            ->assertForbidden()
            ->assertJsonPath('codigo', 'usuario_inactivo');
    }

    public function test_no_se_borra_un_rol_en_uso_ni_se_toca_al_dueno(): void
    {
        $rol = $this->rol(['ventas.ver']);
        $this->empleado($rol);

        $this->deleteJson("/api/roles/{$rol->id}")->assertJsonValidationErrors(['rol']);
        $this->deleteJson('/api/roles/'.$this->rol(['ventas.ver'], 'Libre')->id)->assertNoContent();
        $this->putJson("/api/usuarios/{$this->dueno->id}", ['activo' => false])
            ->assertJsonValidationErrors(['usuario']);

        $this->postJson('/api/roles', ['nombre' => 'cajero uno', 'permisos' => ['ventas.ver']])->assertCreated();
        $this->postJson('/api/roles', ['nombre' => 'Cajero Uno', 'permisos' => ['ventas.ver']])
            ->assertJsonValidationErrors(['nombre']);
        $this->postJson('/api/roles', ['nombre' => 'Raro', 'permisos' => ['todo.poder']])
            ->assertJsonValidationErrors(['permisos.0']);
    }

    public function test_no_se_puede_crear_otro_dueno_ni_usar_roles_ajenos(): void
    {
        $propio = $this->rol(['ventas.ver']);
        $otroDueno = $this->nuevoDueno();
        $ajeno = $this->como($otroDueno)
            ->postJson('/api/roles', ['nombre' => 'De otra', 'permisos' => ['ventas.ver']])->json('data.id');
        $empleadoAjeno = $this->empleado(RolBodega::withoutGlobalScopes()->find($ajeno), $otroDueno);

        $this->como($this->dueno);
        $datos = ['name' => 'X', 'email' => 'x@bodega.test', 'password' => 'clave-segura'];

        $this->postJson('/api/usuarios', [...$datos, 'rol_id' => $ajeno])->assertJsonValidationErrors(['rol_id']);
        $this->putJson("/api/roles/{$ajeno}", ['nombre' => 'Mío', 'permisos' => ['ventas.ver']])->assertNotFound();
        $this->putJson("/api/usuarios/{$empleadoAjeno->id}", ['activo' => false])->assertNotFound();
        $this->getJson('/api/usuarios')->assertJsonCount(1, 'data');

        // Aunque lo pida, el nuevo usuario es un empleado de esta bodega.
        $this->postJson('/api/usuarios', [
            ...$datos, 'rol_id' => $propio->id, 'rol' => 'superadmin', 'empresa_id' => $otroDueno->empresa_id,
        ])->assertCreated()->assertJsonPath('data.es_dueno', false);

        $nuevo = User::where('email', 'x@bodega.test')->first();
        $this->assertSame('vendedor', $nuevo->rol->value);
        $this->assertSame($this->dueno->empresa_id, $nuevo->empresa_id);
    }

    public function test_cada_quien_cambia_su_perfil_y_su_clave(): void
    {
        $empleado = $this->empleado($this->rol(['ventas.ver']));
        $empleado->update(['password' => 'clave-actual']);
        $this->como($empleado);

        $this->putJson('/api/auth/perfil', ['name' => 'Nombre nuevo', 'rol' => 'dueno'])
            ->assertOk()
            ->assertJsonPath('data.name', 'Nombre nuevo')
            ->assertJsonPath('data.rol', 'vendedor');

        $this->putJson('/api/auth/password', ['actual' => 'equivocada', 'password' => 'otra-clave-1'])
            ->assertJsonValidationErrors(['actual']);
        $this->putJson('/api/auth/password', ['actual' => 'clave-actual', 'password' => 'corta'])
            ->assertJsonValidationErrors(['password']);
        $this->putJson('/api/auth/password', ['actual' => 'clave-actual', 'password' => 'otra-clave-1'])
            ->assertNoContent();

        $this->assertTrue(Hash::check('otra-clave-1', $empleado->fresh()->password));
    }

    private function yape(): int
    {
        return collect($this->como($this->dueno)->getJson('/api/medios-pago')->json('data'))
            ->firstWhere('nombre', 'Yape')['id'];
    }

    private function nuevoDueno(): User
    {
        $empresa = Empresa::factory()->conAlquiler()->create();

        return User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);
    }

    private function como(User $usuario): static
    {
        return $this->olvidarSesion()->actingAs($usuario->fresh(), 'api');
    }

    private function rol(array $permisos, string $nombre = 'Empleado'): RolBodega
    {
        $id = $this->como($this->dueno)
            ->postJson('/api/roles', ['nombre' => $nombre, 'permisos' => $permisos])
            ->assertCreated()->json('data.id');

        return RolBodega::withoutGlobalScopes()->find($id);
    }

    private function empleado(RolBodega $rol, ?User $dueno = null): User
    {
        return User::factory()->create([
            'empresa_id' => ($dueno ?? $this->dueno)->empresa_id, 'rol' => 'vendedor', 'rol_id' => $rol->id,
        ]);
    }

    /** @return array{int, int} un producto a S/ 1 (cuesta 0.50) y su presentación */
    private function productoConStock(): array
    {
        $this->como($this->dueno);
        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Galletas'])->json('data.id');
        $producto = $this->postJson('/api/productos', [
            'nombre' => 'Galleta', 'categoria_id' => $categoria, 'unidad_base' => 'unidad',
            'presentaciones' => [
                ['nombre' => 'Unidad', 'factor' => 1, 'se_compra' => true, 'se_vende' => true, 'precio_venta' => 1],
            ],
        ])->assertCreated()->json('data');
        $unidad = $producto['presentaciones'][0]['id'];
        $this->postJson('/api/compras', ['lineas' => [
            ['presentacion_id' => $unidad, 'cantidad' => 10, 'costo_unitario' => 0.5],
        ]])->assertCreated();

        return [$producto['id'], $unidad];
    }
}
