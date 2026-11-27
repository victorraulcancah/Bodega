<?php

namespace Tests\Feature;

use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Inertia\Testing\AssertableInertia;
use Tests\TestCase;

class PanelWebTest extends TestCase
{
    use RefreshDatabase;

    /** Con esta cabecera Sanctum trata la petición como hecha desde el panel. */
    private const DESDE_EL_PANEL = ['Referer' => 'http://localhost'];

    protected function setUp(): void
    {
        parent::setUp();

        // Las pruebas no dependen de haber compilado el JavaScript.
        $this->withoutVite();
    }

    public function test_sin_sesion_el_panel_lleva_al_login(): void
    {
        $this->get('/')->assertRedirect('/admin');
        $this->get('/admin')->assertRedirect('/login');
        $this->get('/login')->assertInertia(fn (AssertableInertia $pagina) => $pagina->component('Auth/Login'));
    }

    public function test_el_superadministrador_entra_con_sesion_y_sin_token(): void
    {
        $admin = User::factory()->superAdmin()->create();

        $this->postJson('/api/auth/login', ['email' => $admin->email, 'password' => 'password'], self::DESDE_EL_PANEL)
            ->assertOk()
            ->assertJsonMissingPath('token');

        $this->assertAuthenticatedAs($admin, 'web');
        $this->assertDatabaseCount('personal_access_tokens', 0);

        $this->get('/admin')
            ->assertInertia(fn (AssertableInertia $pagina) => $pagina->component('Admin/Empresas/Index'));
        $this->get('/admin/empresas/7')
            ->assertInertia(fn (AssertableInertia $pagina) => $pagina
                ->component('Admin/Empresas/Show')
                ->where('empresaId', 7));
        $this->get('/login')->assertRedirect('/admin');
    }

    public function test_cierra_la_sesion_del_panel(): void
    {
        $admin = User::factory()->superAdmin()->create();

        $this->actingAs($admin, 'web')
            ->postJson('/api/auth/logout', [], self::DESDE_EL_PANEL)
            ->assertNoContent();

        $this->assertGuest('web');
    }

    public function test_un_dueno_no_puede_iniciar_sesion_en_el_panel(): void
    {
        $empresa = Empresa::factory()->conAlquiler()->create();
        $dueno = User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);

        $this->postJson('/api/auth/login', ['email' => $dueno->email, 'password' => 'password'], self::DESDE_EL_PANEL)
            ->assertForbidden()
            ->assertJsonPath('codigo', 'solo_administrador');

        $this->assertGuest('web');
    }

    public function test_un_dueno_con_sesion_no_abre_las_pantallas_del_panel(): void
    {
        $empresa = Empresa::factory()->conAlquiler()->create();
        $dueno = User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);

        $this->actingAs($dueno, 'web')->get('/admin')->assertForbidden();
    }
}
