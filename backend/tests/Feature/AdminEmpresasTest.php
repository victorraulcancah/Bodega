<?php

namespace Tests\Feature;

use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminEmpresasTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $this->travelTo('2026-01-15 10:00:00');
        $this->actingAs(User::factory()->superAdmin()->create(), 'api');
    }

    /** @return array<string, mixed> */
    private function datos(array $cambios = []): array
    {
        return array_replace_recursive([
            'nombre' => 'Bodega Rosita',
            'ruc' => '20123456789',
            'dueno' => ['name' => 'Rosa', 'email' => 'rosa@bodega.test', 'password' => 'clave-segura'],
            'suscripcion' => ['meses' => 1, 'monto' => 50],
        ], $cambios);
    }

    public function test_registra_empresa_con_dueno_y_primer_periodo(): void
    {
        $this->postJson('/api/admin/empresas', $this->datos())
            ->assertCreated()
            ->assertJsonPath('data.situacion', 'vigente')
            ->assertJsonPath('data.vence_el', '2026-02-14')
            ->assertJsonPath('data.dias_restantes', 30)
            ->assertJsonPath('data.dueno.email', 'rosa@bodega.test');

        $dueno = User::where('email', 'rosa@bodega.test')->firstOrFail();
        $this->assertSame('dueno', $dueno->rol->value);
        $this->assertNotNull($dueno->empresa_id);
        $this->assertNotSame('clave-segura', $dueno->password);
    }

    public function test_no_queda_nada_a_medias_si_los_datos_son_invalidos(): void
    {
        User::factory()->create(['email' => 'rosa@bodega.test']);

        $this->postJson('/api/admin/empresas', $this->datos(['suscripcion' => ['meses' => 0]]))
            ->assertStatus(422)
            ->assertJsonValidationErrors(['dueno.email', 'suscripcion.meses']);

        $this->assertDatabaseCount('empresas', 0);
    }

    public function test_editar_la_empresa_cambia_los_datos_y_la_clave_del_dueno(): void
    {
        $id = $this->postJson('/api/admin/empresas', $this->datos())->json('data.id');
        $dueno = User::where('email', 'rosa@bodega.test')->firstOrFail();
        $cambio = ['nombre' => 'Bodega Rosita', 'ruc' => '20123456789'];

        // Sin tocar al dueño, nada le cambia.
        $this->putJson("/api/admin/empresas/{$id}", [...$cambio, 'telefono' => '999888777'])
            ->assertOk()
            ->assertJsonPath('data.dueno.email', 'rosa@bodega.test');
        $this->assertTrue(Hash::check('clave-segura', $dueno->fresh()->password));

        // El nombre y el correo cambian; la contraseña vacía deja la que tenía.
        $this->putJson("/api/admin/empresas/{$id}", [
            ...$cambio,
            'dueno' => ['name' => 'Rosa Mejía', 'email' => ' ROSA2@Bodega.test ', 'password' => ''],
        ])->assertOk()
            ->assertJsonPath('data.dueno.name', 'Rosa Mejía')
            ->assertJsonPath('data.dueno.email', 'rosa2@bodega.test');
        $this->assertTrue(Hash::check('clave-segura', $dueno->fresh()->password));

        // La contraseña nueva es la que sirve para ingresar.
        $this->putJson("/api/admin/empresas/{$id}", [
            ...$cambio,
            'dueno' => ['name' => 'Rosa Mejía', 'email' => 'rosa2@bodega.test', 'password' => 'otra-clave-123'],
        ])->assertOk();
        $this->assertTrue(Hash::check('otra-clave-123', $dueno->fresh()->password));
        $this->postJson('/api/auth/login', ['email' => 'rosa2@bodega.test', 'password' => 'otra-clave-123'])
            ->assertOk();
    }

    public function test_editar_al_dueno_valida_el_correo_y_la_clave(): void
    {
        $id = $this->postJson('/api/admin/empresas', $this->datos())->json('data.id');
        User::factory()->create(['email' => 'ocupado@bodega.test']);
        $cambio = ['nombre' => 'Bodega Rosita'];

        $this->putJson("/api/admin/empresas/{$id}", [
            ...$cambio, 'dueno' => ['name' => 'Rosa', 'email' => 'ocupado@bodega.test'],
        ])->assertStatus(422)->assertJsonValidationErrors('dueno.email');
        $this->putJson("/api/admin/empresas/{$id}", [
            ...$cambio, 'dueno' => ['name' => 'Rosa', 'email' => 'rosa@bodega.test', 'password' => 'corta'],
        ])->assertStatus(422)->assertJsonValidationErrors('dueno.password');
        // Su propio correo no cuenta como repetido.
        $this->putJson("/api/admin/empresas/{$id}", [
            ...$cambio, 'dueno' => ['name' => 'Rosa', 'email' => 'rosa@bodega.test'],
        ])->assertOk();
    }

    public function test_renovar_antes_de_vencer_empieza_al_dia_siguiente(): void
    {
        $id = $this->postJson('/api/admin/empresas', $this->datos())->json('data.id');

        $this->postJson("/api/admin/empresas/{$id}/suscripciones", ['meses' => 2, 'monto' => 90])
            ->assertCreated()
            ->assertJsonPath('data.fecha_inicio', '2026-02-15')
            ->assertJsonPath('data.fecha_fin', '2026-04-14');

        $this->getJson("/api/admin/empresas/{$id}/suscripciones")->assertOk()->assertJsonCount(2, 'data');
    }

    public function test_renovar_una_vencida_empieza_hoy(): void
    {
        $empresa = Empresa::factory()->conAlquiler(-60, -20)->create();

        $this->postJson("/api/admin/empresas/{$empresa->id}/suscripciones", ['meses' => 1, 'monto' => 50])
            ->assertCreated()
            ->assertJsonPath('data.fecha_inicio', '2026-01-15');

        $this->getJson("/api/admin/empresas/{$empresa->id}")->assertJsonPath('data.situacion', 'vigente');
    }

    public function test_filtra_y_resume_por_situacion(): void
    {
        Empresa::factory()->conAlquiler(-10, 60)->create(['nombre' => 'Al dia']);
        Empresa::factory()->conAlquiler(-10, 3)->create(['nombre' => 'Por vencer']);
        Empresa::factory()->conAlquiler(-60, -1)->create(['nombre' => 'Vencida']);
        Empresa::factory()->conAlquiler()->create(['nombre' => 'Suspendida', 'estado' => 'suspendida']);

        $this->getJson('/api/admin/empresas/resumen')->assertExactJson(['data' => [
            'total' => 4, 'vigente' => 1, 'por_vencer' => 1, 'vencida' => 1, 'suspendida' => 1,
        ]]);

        foreach (['vigente' => 'Al dia', 'por_vencer' => 'Por vencer', 'vencida' => 'Vencida', 'suspendida' => 'Suspendida'] as $situacion => $nombre) {
            $this->getJson("/api/admin/empresas?situacion={$situacion}")
                ->assertJsonCount(1, 'data')
                ->assertJsonPath('data.0.nombre', $nombre)
                ->assertJsonPath('data.0.situacion', $situacion);
        }

        $this->getJson('/api/admin/empresas?buscar=venc')->assertJsonCount(2, 'data');
    }

    public function test_edita_y_suspende(): void
    {
        $empresa = Empresa::factory()->conAlquiler()->create(['ruc' => '20999999999']);

        // Conservar su propio RUC no debe dar error de duplicado.
        $this->putJson("/api/admin/empresas/{$empresa->id}", ['nombre' => 'Nuevo nombre', 'ruc' => '20999999999'])
            ->assertOk()
            ->assertJsonPath('data.nombre', 'Nuevo nombre');

        $this->patchJson("/api/admin/empresas/{$empresa->id}/estado", ['estado' => 'suspendida'])
            ->assertOk()
            ->assertJsonPath('data.situacion', 'suspendida');
    }
}
