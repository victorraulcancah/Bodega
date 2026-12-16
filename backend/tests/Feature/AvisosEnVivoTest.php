<?php

namespace Tests\Feature;

use App\Events\DatosActualizados;
use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Tests\TestCase;

class AvisosEnVivoTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([DatosActualizados::class]);
        $empresa = Empresa::factory()->conAlquiler()->create();
        $this->dueno = User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);
        $this->actingAs($this->dueno->fresh(), 'api');
    }

    private function seAviso(string $modulo): void
    {
        Event::assertDispatched(
            DatosActualizados::class,
            fn (DatosActualizados $e) => $e->empresaId === $this->dueno->empresa_id && $e->modulo === $modulo,
        );
    }

    public function test_avisa_cuando_se_registra_un_cliente(): void
    {
        $this->postJson('/api/clientes', ['nombre' => 'Rosa'])->assertSuccessful();

        $this->seAviso('clientes');
    }

    public function test_avisa_cuando_se_abre_la_caja(): void
    {
        $this->postJson('/api/caja/abrir', ['monto_apertura' => 50])->assertCreated();

        $this->seAviso('caja');
    }

    public function test_avisa_cuando_se_crea_una_clasificacion_y_un_rol(): void
    {
        $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])->assertSuccessful();
        $this->postJson('/api/roles', ['nombre' => 'Cajero', 'permisos' => ['caja.ver']])->assertCreated();

        $this->seAviso('clasificaciones');
        $this->seAviso('roles');
    }

    public function test_no_avisa_por_consultar(): void
    {
        $this->getJson('/api/clientes')->assertOk();

        Event::assertNotDispatched(DatosActualizados::class);
    }

    public function test_no_avisa_si_no_se_pudo_guardar(): void
    {
        $this->postJson('/api/clientes', [])->assertUnprocessable();

        Event::assertNotDispatched(DatosActualizados::class);
    }

    public function test_el_aviso_solo_va_a_su_bodega_y_no_lleva_datos(): void
    {
        $evento = new DatosActualizados(7, 'clientes');

        $this->assertSame('private-empresa.7', $evento->broadcastOn()->name);
        $this->assertSame(['modulo' => 'clientes'], $evento->broadcastWith());
    }
}
