<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/** Anticipos, línea de crédito y estado de cuenta. */
class CreditoTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    private int $cliente;

    /** @var array<string, mixed> Unidad a S/ 10 */
    private array $producto;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->dueno = $this->usuario('dueno');
        $this->como($this->dueno);

        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->json('data.id');
        $this->producto = $this->postJson('/api/productos', [
            'nombre' => 'Aceite', 'categoria_id' => $categoria, 'unidad_base' => 'unidad',
            'presentaciones' => [
                ['nombre' => 'Unidad', 'factor' => 1, 'precio_venta' => 10, 'se_vende' => true, 'se_compra' => true],
            ],
        ])->assertCreated()->json('data');
        $this->postJson('/api/compras', ['lineas' => [
            ['presentacion_id' => $this->presentacion(), 'cantidad' => 100, 'costo_unitario' => 6],
        ]])->assertCreated();
        $this->cliente = $this->postJson('/api/clientes', ['nombre' => 'Ana'])->assertCreated()->json('data.id');
        $this->postJson('/api/caja/abrir', ['monto_apertura' => 100])->assertCreated();
    }

    public function test_el_anticipo_entra_a_caja_y_cubre_lo_que_se_lleva_fiado(): void
    {
        $this->anticipar(50)->assertOk()->assertJsonPath('data.a_favor', 50)->assertJsonPath('data.deuda', 0);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 150);
        $this->getJson('/api/cuentas-por-cobrar')->assertJsonPath('data.a_favor.0.saldo', 50);

        $this->travel(1)->minutes();
        $this->fiar(3)->assertCreated()->assertJsonPath('data.pagado', 30);
        $this->estado()->assertJsonPath('data.a_favor', 20)->assertJsonPath('data.deuda', 0);

        // Lo que no alcanza queda como deuda.
        $this->fiar(3)->assertCreated();
        $this->estado()
            ->assertJsonPath('data.a_favor', 0)
            ->assertJsonPath('data.deuda', 10)
            ->assertJsonCount(3, 'data.movimientos')
            ->assertJsonPath('data.movimientos.0.saldo', -50)
            ->assertJsonPath('data.movimientos.2.saldo', 10);
        // El fiado cubierto no vuelve a sumar a la caja.
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 150);
    }

    public function test_un_anticipo_paga_primero_la_deuda_y_al_anular_la_venta_vuelve(): void
    {
        $venta = $this->fiar(3)->assertCreated()->json('data.id');
        $this->anticipar(40)->assertJsonPath('data.deuda', 0)->assertJsonPath('data.a_favor', 10);

        $this->postJson("/api/ventas/{$venta}/anular", ['motivo' => 'Se equivocó'])->assertOk();
        $this->estado()->assertJsonPath('data.a_favor', 40)->assertJsonPath('data.deuda', 0);
    }

    public function test_devolver_saca_de_la_caja_solo_lo_que_tiene_a_favor(): void
    {
        $this->anticipar(50)->assertOk();

        $this->dinero('devoluciones', 60)->assertJsonValidationErrors('monto');
        $this->dinero('devoluciones', 20)->assertOk()->assertJsonPath('data.a_favor', 30);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 130);
    }

    public function test_repetir_la_referencia_no_anota_dos_veces(): void
    {
        $this->anticipar(50, 'abc')->assertOk();
        $this->anticipar(50, 'abc')->assertOk()->assertJsonPath('data.a_favor', 50);
    }

    public function test_la_linea_de_credito_pone_tope_a_lo_fiado(): void
    {
        $this->linea(25)->assertOk()->assertJsonPath('data.disponible', 25);

        $this->fiar(2)->assertCreated();
        $this->fiar(1)->assertJsonValidationErrors('cliente');
        $this->estado()->assertJsonPath('data.deuda', 20)->assertJsonPath('data.disponible', 5);
        $this->getJson("/api/productos/{$this->producto['id']}")->assertJsonPath('data.stock', 98);

        // Lo adelantado amplía lo que puede llevarse.
        $this->anticipar(30)->assertJsonPath('data.disponible', 35);
        $this->fiar(3)->assertCreated();

        $this->linea(null)->assertOk()->assertJsonPath('data.disponible', null);
        $this->fiar(20)->assertCreated();
    }

    public function test_el_estado_de_cuenta_sale_en_pdf_y_pide_permiso(): void
    {
        $this->fiar(2)->assertCreated();

        $pdf = $this->get("/api/clientes/{$this->cliente}/estado-de-cuenta/pdf")->assertOk()->getContent();
        $this->assertStringStartsWith('%PDF', $pdf);

        $this->como($this->usuario('vendedor', $this->dueno->empresa));
        $this->linea(100)->assertForbidden();

        $this->como($this->usuario('dueno'));
        $this->estado()->assertNotFound();
    }

    private function usuario(string $rol, ?Empresa $empresa = null): User
    {
        $empresa ??= Empresa::factory()->conAlquiler()->create();

        return User::factory()->create(['empresa_id' => $empresa->id, 'rol' => $rol]);
    }

    private function como(User $usuario): static
    {
        return $this->olvidarSesion()->actingAs($usuario->fresh(), 'api');
    }

    private function estado(): TestResponse
    {
        return $this->getJson("/api/clientes/{$this->cliente}/estado-de-cuenta");
    }

    private function linea(?float $limite): TestResponse
    {
        return $this->putJson("/api/clientes/{$this->cliente}/linea-de-credito", ['limite_credito' => $limite]);
    }

    private function anticipar(float $monto, ?string $referencia = null): TestResponse
    {
        return $this->dinero('anticipos', $monto, $referencia);
    }

    private function dinero(string $ruta, float $monto, ?string $referencia = null): TestResponse
    {
        return $this->postJson("/api/clientes/{$this->cliente}/{$ruta}", [
            'monto' => $monto, 'medio_pago_id' => $this->medio('efectivo'), 'referencia_externa' => $referencia,
        ]);
    }

    private function fiar(int $unidades): TestResponse
    {
        return $this->postJson('/api/ventas', [
            'medio_pago_id' => $this->medio('fiado'),
            'cliente_id' => $this->cliente,
            'lineas' => [
                ['presentacion_id' => $this->presentacion(), 'cantidad' => $unidades],
            ],
        ]);
    }

    private function presentacion(): int
    {
        return $this->producto['presentaciones'][0]['id'];
    }

    private function medio(string $tipo): int
    {
        return collect($this->getJson('/api/medios-pago')->json('data'))->first(fn (array $m) => strcasecmp($m['nombre'], $tipo) === 0)['id'];
    }
}
