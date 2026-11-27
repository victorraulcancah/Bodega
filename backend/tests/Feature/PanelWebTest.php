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

    /** La cabecera que el panel añade a todas sus peticiones. */
    private const DESDE_EL_PANEL = ['X-Requested-With' => 'XMLHttpRequest'];

    protected function setUp(): void
    {
        parent::setUp();

        // Las pruebas no dependen de haber compilado el JavaScript.
        $this->withoutVite();
    }

    private function iniciarSesion(User $usuario, bool $recordar = false)
    {
        return $this->postJson('/api/auth/login', [
            'email' => $usuario->email, 'password' => 'password', 'panel' => true, 'recordar' => $recordar,
        ], self::DESDE_EL_PANEL);
    }

    private function conCookie(string $token): static
    {
        return $this->olvidarSesion()->withCredentials()->withUnencryptedCookie('token', $token);
    }

    public function test_sin_sesion_el_panel_lleva_al_login(): void
    {
        $this->get('/')->assertRedirect('/admin');
        $this->get('/admin')->assertRedirect('/login');
        $this->get('/login')->assertInertia(fn (AssertableInertia $pagina) => $pagina->component('Auth/Login'));
    }

    public function test_el_panel_recibe_el_token_solo_en_una_cookie_protegida(): void
    {
        $admin = User::factory()->superAdmin()->create();

        $respuesta = $this->iniciarSesion($admin)->assertOk()->assertJsonMissingPath('token');
        $cookie = $respuesta->getCookie('token', false);

        $this->assertTrue($cookie->isHttpOnly());
        $this->assertSame('strict', $cookie->getSameSite());
        $this->assertSame(0, $cookie->getExpiresTime(), 'Sin "recordar" dura lo que el navegador.');

        $this->conCookie($cookie->getValue())->get('/admin')
            ->assertInertia(fn (AssertableInertia $pagina) => $pagina->component('Admin/Empresas/Index'));
        $this->conCookie($cookie->getValue())->get('/admin/empresas/7')
            ->assertInertia(fn (AssertableInertia $pagina) => $pagina->where('empresaId', 7));
        $this->conCookie($cookie->getValue())->get('/login')->assertRedirect('/admin');
        $this->conCookie($cookie->getValue())->getJson('/api/admin/empresas')->assertOk();
    }

    public function test_recordar_se_conserva_al_renovar(): void
    {
        $cookie = $this->iniciarSesion(User::factory()->superAdmin()->create(), true)->getCookie('token', false);
        $this->assertGreaterThan(now()->addDays(10)->timestamp, $cookie->getExpiresTime());

        $nueva = $this->conCookie($cookie->getValue())
            ->postJson('/api/auth/refresh', [], self::DESDE_EL_PANEL)
            ->assertOk()
            ->assertJsonMissingPath('token')
            ->getCookie('token', false);

        $this->assertNotSame($cookie->getValue(), $nueva->getValue());
        $this->assertGreaterThan(now()->addDays(10)->timestamp, $nueva->getExpiresTime());
    }

    public function test_con_cookie_un_cambio_sin_la_cabecera_del_panel_se_rechaza(): void
    {
        $token = $this->iniciarSesion(User::factory()->superAdmin()->create())->getCookie('token', false)->getValue();
        $empresa = Empresa::factory()->create();

        $this->conCookie($token)
            ->patchJson("/api/admin/empresas/{$empresa->id}/estado", ['estado' => 'suspendida'])
            ->assertForbidden();

        $this->conCookie($token)
            ->patchJson("/api/admin/empresas/{$empresa->id}/estado", ['estado' => 'suspendida'], self::DESDE_EL_PANEL)
            ->assertOk();
    }

    public function test_cierra_la_sesion_del_panel(): void
    {
        $token = $this->iniciarSesion(User::factory()->superAdmin()->create())->getCookie('token', false)->getValue();

        $this->conCookie($token)->postJson('/api/auth/logout', [], self::DESDE_EL_PANEL)
            ->assertNoContent()
            ->assertCookieExpired('token');

        $this->conCookie($token)->getJson('/api/auth/me')->assertUnauthorized();
        $this->conCookie($token)->postJson('/api/auth/refresh', [], self::DESDE_EL_PANEL)->assertUnauthorized();
    }

    public function test_un_dueno_no_puede_entrar_al_panel(): void
    {
        $empresa = Empresa::factory()->conAlquiler()->create();
        $dueno = User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);

        $this->iniciarSesion($dueno)->assertForbidden()->assertJsonPath('codigo', 'solo_administrador');

        $this->olvidarSesion()->actingAs($dueno, 'api')->get('/admin')->assertForbidden();
    }

    public function test_el_token_no_se_acepta_en_la_direccion(): void
    {
        $token = $this->iniciarSesion(User::factory()->superAdmin()->create())->getCookie('token', false)->getValue();

        $this->olvidarSesion()->getJson("/api/auth/me?token={$token}")->assertUnauthorized();
    }
}
