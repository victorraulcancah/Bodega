<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/** Pagar la compra al contado y recibir después lo comprado. */
class ComprasPagoYRecepcionTest extends TestCase
{
    use RefreshDatabase;

    private int $producto;

    private int $presentacion;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $empresa = Empresa::factory()->conAlquiler()->create();
        $this->actingAs(User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']), 'api');

        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])->json('data.id');
        $producto = $this->postJson('/api/productos', [
            'nombre' => 'Galleta',
            'categoria_id' => $categoria,
            'unidad_base' => 'unidad',
            'presentaciones' => [['nombre' => 'Unidad', 'factor' => 1, 'precio_venta' => 1, 'se_compra' => true, 'se_vende' => true]],
        ])->assertCreated()->json('data');

        $this->producto = $producto['id'];
        $this->presentacion = $producto['presentaciones'][0]['id'];
    }

    public function test_pagar_en_efectivo_saca_el_dinero_de_la_caja_y_anular_lo_devuelve(): void
    {
        $this->abrirCaja(100);

        $compra = $this->comprar(['medio_pago_id' => $this->medio('efectivo'), 'de_caja' => true])
            ->assertCreated()
            ->assertJsonPath('data.pago.de_caja', true)
            ->assertJsonPath('data.deuda', null)
            ->json('data.id');
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 70);

        $this->postJson("/api/compras/{$compra}/anular", ['motivo' => 'Se equivocó'])->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 100);
        $this->assertStock(0);
    }

    public function test_pagar_en_efectivo_de_otro_lado_no_toca_la_caja(): void
    {
        $this->abrirCaja(100);

        $this->comprar(['medio_pago_id' => $this->medio('efectivo'), 'de_caja' => false])
            ->assertCreated()
            ->assertJsonPath('data.pago.de_caja', false);

        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 100);
    }

    public function test_con_la_caja_cerrada_o_sin_efectivo_no_se_registra_nada(): void
    {
        $pago = ['medio_pago_id' => $this->medio('efectivo'), 'de_caja' => true];

        $this->comprar($pago)->assertJsonValidationErrors('de_caja');
        $this->abrirCaja(10);
        $this->comprar($pago)->assertJsonValidationErrors('monto');

        $this->getJson('/api/compras')->assertJsonCount(0, 'data');
        $this->assertStock(0);
    }

    public function test_al_contado_no_se_puede_pagar_con_fiado(): void
    {
        $this->comprar(['medio_pago_id' => $this->medio('credito')])->assertJsonValidationErrors('medio_pago_id');
    }

    public function test_lo_que_esta_por_recibir_entra_al_stock_recien_al_recibirlo(): void
    {
        $compra = $this->comprar(['por_recibir' => true])
            ->assertCreated()
            ->assertJsonPath('data.por_recibir.0.producto', 'Galleta')
            ->assertJsonCount(0, 'data.lineas')
            ->json('data.id');

        $this->assertStock(0);
        $this->getJson('/api/compras?por_recibir=1')->assertJsonCount(1, 'data');

        $this->postJson("/api/compras/{$compra}/recibir")
            ->assertOk()
            ->assertJsonPath('data.por_recibir', null)
            ->assertJsonCount(1, 'data.lineas');
        $this->assertStock(60);

        // Repetirlo no lo mete dos veces.
        $this->postJson("/api/compras/{$compra}/recibir")->assertOk();
        $this->assertStock(60);
        $this->getJson('/api/compras?por_recibir=1')->assertJsonCount(0, 'data');
    }

    public function test_anular_lo_que_nunca_llego_no_toca_el_stock(): void
    {
        $compra = $this->comprar(['por_recibir' => true])->json('data.id');

        $this->postJson("/api/compras/{$compra}/anular", ['motivo' => 'No llegó'])->assertOk();
        $this->assertStock(0);
        $this->postJson("/api/compras/{$compra}/recibir")->assertJsonValidationErrors('compra');
        $this->getJson('/api/compras?por_recibir=1')->assertJsonCount(0, 'data');
    }

    public function test_al_credito_y_por_recibir_queda_en_cuentas_por_pagar(): void
    {
        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora'])->assertCreated()->json('data.id');

        $this->comprar(['por_recibir' => true, 'credito' => true, 'proveedor_id' => $proveedor])->assertCreated();

        $this->getJson('/api/cuentas-por-pagar')->assertJsonPath('data.total', 30);
    }

    private function comprar(array $extra): TestResponse
    {
        return $this->postJson('/api/compras', [
            'lineas' => [['presentacion_id' => $this->presentacion, 'cantidad' => 60, 'costo_unitario' => 0.5]],
            ...$extra,
        ]);
    }

    private function abrirCaja(float $monto): void
    {
        $this->postJson('/api/caja/abrir', ['monto_apertura' => $monto])->assertSuccessful();
    }

    private function medio(string $tipo): int
    {
        return collect($this->getJson('/api/medios-pago')->json('data'))->firstWhere('tipo', $tipo)['id'];
    }

    private function assertStock(float $esperado): void
    {
        $this->assertEquals($esperado, $this->getJson("/api/productos/{$this->producto}")->json('data.stock'));
    }
}
