<?php

namespace Tests\Feature;

use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/** Autocompletar por DNI o RUC sin que la clave salga del servidor. */
class ConsultaDocumentoTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config()->set('services.apisperu.token', 'clave-de-prueba');
        Http::preventStrayRequests();
    }

    public function test_un_ruc_devuelve_sus_datos_y_no_se_vuelve_a_pedir(): void
    {
        Http::fake(['dniruc.apisperu.com/*' => Http::response([
            'ruc' => '20100000001', 'razonSocial' => 'DISTRIBUIDORA PRUEBA SAC', 'nombreComercial' => '-',
            'estado' => 'ACTIVO', 'condicion' => 'HABIDO', 'direccion' => 'AV. PRUEBA 123',
            'ubigeo' => '150101', 'departamento' => 'LIMA', 'provincia' => 'LIMA', 'distrito' => 'LIMA',
        ])]);
        $this->entrar('dueno');

        foreach ([1, 2] as $vez) {
            $this->getJson('/api/documentos/20100000001')
                ->assertOk()
                ->assertJsonPath('data.tipo', 'RUC')
                ->assertJsonPath('data.nombre', 'DISTRIBUIDORA PRUEBA SAC')
                ->assertJsonPath('data.nombre_comercial', null)
                ->assertJsonPath('data.direccion', 'AV. PRUEBA 123')
                ->assertJsonPath('data.ubigeo', '150101')
                ->assertDontSee('clave-de-prueba');
        }

        Http::assertSentCount(1);
    }

    public function test_un_dni_junta_nombres_y_apellidos(): void
    {
        Http::fake(['*' => Http::response([
            'success' => true, 'dni' => '00000001', 'nombres' => 'ANA',
            'apellidoPaterno' => 'PRUEBA', 'apellidoMaterno' => 'DEMO',
        ])]);
        $this->entrar('dueno');

        $this->getJson('/api/documentos/00000001')
            ->assertOk()
            ->assertJsonPath('data.tipo', 'DNI')
            ->assertJsonPath('data.nombre', 'ANA PRUEBA DEMO')
            ->assertJsonPath('data.direccion', null);
    }

    public function test_lo_que_no_existe_o_no_responde_se_dice_claro(): void
    {
        $this->entrar('dueno');

        Http::fake(['*' => Http::sequence()
            ->push(['success' => false, 'message' => 'No se encontraron resultados.'])
            ->push('caido', 500)]);

        $this->getJson('/api/documentos/00000000')
            ->assertJsonValidationErrors(['numero' => 'No se encontraron datos']);
        $this->getJson('/api/documentos/00000000')
            ->assertJsonValidationErrors(['numero' => 'no está disponible']);
        $this->getJson('/api/documentos/123')
            ->assertJsonValidationErrors(['numero' => 'DNI de 8 dígitos']);
    }

    public function test_sin_clave_no_se_llama_a_nadie(): void
    {
        config()->set('services.apisperu.token', null);
        Http::fake();
        $this->entrar('dueno');

        $this->getJson('/api/documentos/00000001')->assertJsonValidationErrors('numero');
        Http::assertNothingSent();
    }

    public function test_hace_falta_sesion_y_el_panel_tiene_su_ruta(): void
    {
        Http::fake(['*' => Http::response(['razonSocial' => 'EMPRESA PRUEBA', 'estado' => 'ACTIVO'])]);

        $this->getJson('/api/documentos/20100000001')->assertUnauthorized();

        $this->entrar('dueno');
        $this->getJson('/api/admin/documentos/20100000001')->assertForbidden();

        $this->como(User::factory()->create(['empresa_id' => null, 'rol' => 'superadmin']));
        $this->getJson('/api/admin/documentos/20100000001')
            ->assertOk()
            ->assertJsonPath('data.nombre', 'EMPRESA PRUEBA');
    }

    private function entrar(string $rol): void
    {
        $empresa = Empresa::factory()->conAlquiler()->create();
        $this->como(User::factory()->create(['empresa_id' => $empresa->id, 'rol' => $rol]));
    }

    private function como(User $usuario): void
    {
        $this->olvidarSesion()->actingAs($usuario->fresh(), 'api');
    }
}
