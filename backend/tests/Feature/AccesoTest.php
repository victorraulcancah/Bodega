<?php

namespace Tests\Feature;

use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AccesoTest extends TestCase
{
    use RefreshDatabase;

    private function duenoDe(Empresa $empresa, array $atributos = []): User
    {
        return User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno', ...$atributos]);
    }

    private function login(User $usuario, string $password = 'password')
    {
        return $this->postJson('/api/auth/login', ['email' => $usuario->email, 'password' => $password]);
    }

    public function test_un_dueno_con_alquiler_vigente_inicia_sesion(): void
    {
        $empresa = Empresa::factory()->conAlquiler()->create();
        $usuario = $this->duenoDe($empresa);

        $token = $this->login($usuario)
            ->assertOk()
            ->assertJsonPath('usuario.empresa.situacion', 'vigente')
            ->json('token');

        $this->conToken($token)->getJson('/api/auth/me')->assertOk();
    }

    public function test_el_correo_no_distingue_mayusculas(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler()->create(), ['email' => 'dueno@bodega.test']);

        $this->postJson('/api/auth/login', ['email' => ' Dueno@Bodega.test ', 'password' => 'password'])
            ->assertOk();
    }

    public function test_credenciales_incorrectas(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler()->create());

        $this->login($usuario, 'otra-clave')->assertStatus(422)->assertJsonValidationErrors('email');
    }

    public function test_alquiler_vencido_no_entra(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler(-40, -1)->create());

        $this->login($usuario)->assertForbidden()->assertJsonPath('codigo', 'suscripcion_vencida');
    }

    public function test_el_ultimo_dia_del_alquiler_todavia_entra(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler(-30, 0)->create());

        $this->login($usuario)->assertOk()->assertJsonPath('usuario.empresa.situacion', 'por_vencer');
    }

    public function test_un_periodo_que_aun_no_empieza_no_da_acceso(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler(1, 30)->create());

        $this->login($usuario)->assertForbidden()->assertJsonPath('codigo', 'suscripcion_vencida');
    }

    public function test_empresa_suspendida_no_entra(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler()->create(['estado' => 'suspendida']));

        $this->login($usuario)->assertForbidden()->assertJsonPath('codigo', 'empresa_suspendida');
    }

    public function test_usuario_inactivo_no_entra(): void
    {
        $usuario = $this->duenoDe(Empresa::factory()->conAlquiler()->create(), ['activo' => false]);

        $this->login($usuario)->assertForbidden()->assertJsonPath('codigo', 'usuario_inactivo');
    }

    public function test_el_token_se_renueva_y_el_anterior_deja_de_servir(): void
    {
        $token = $this->login($this->duenoDe(Empresa::factory()->conAlquiler()->create()))->json('token');

        // Ya expirado, pero dentro del plazo de renovación.
        $this->travel(2)->hours();
        $this->conToken($token)->getJson('/api/auth/me')->assertUnauthorized();

        $nuevo = $this->conToken($token)->postJson('/api/auth/refresh')->assertOk()->json('token');

        $this->conToken($nuevo)->getJson('/api/auth/me')->assertOk();
        $this->conToken($token)->postJson('/api/auth/refresh')->assertUnauthorized();
    }

    public function test_una_empresa_vencida_no_puede_renovar_el_token(): void
    {
        $token = $this->login($this->duenoDe(Empresa::factory()->conAlquiler(-5, 0)->create()))->json('token');

        $this->travel(1)->days();

        $this->conToken($token)->postJson('/api/auth/refresh')
            ->assertForbidden()
            ->assertJsonPath('codigo', 'suscripcion_vencida');
    }

    public function test_al_vencer_se_corta_una_sesion_abierta_y_aun_puede_salir(): void
    {
        config(['jwt.ttl' => 60 * 24 * 10]);
        $empresa = Empresa::factory()->conAlquiler(-5, 2)->create();
        $token = $this->login($this->duenoDe($empresa))->json('token');

        $this->travel(3)->days();

        $this->conToken($token)->getJson('/api/auth/me')
            ->assertForbidden()
            ->assertJsonPath('codigo', 'suscripcion_vencida');

        $this->conToken($token)->postJson('/api/auth/logout')->assertNoContent();
        $this->conToken($token)->postJson('/api/auth/refresh')->assertUnauthorized();
    }

    public function test_sin_sesion_responde_401_aunque_no_pida_json(): void
    {
        $this->get('/api/auth/me')->assertUnauthorized();
    }

    public function test_un_dueno_no_puede_administrar_empresas(): void
    {
        $token = $this->login($this->duenoDe(Empresa::factory()->conAlquiler()->create()))->json('token');

        $this->conToken($token)->getJson('/api/admin/empresas')->assertForbidden();
    }
}
