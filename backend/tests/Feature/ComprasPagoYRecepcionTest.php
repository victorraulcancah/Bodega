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

    public function test_pago_mixto_saca_de_la_caja_solo_el_efectivo(): void
    {
        $this->abrirCaja(100);

        $compra = $this->comprar(['de_caja' => true, 'pagos' => [
            ['medio_pago_id' => $this->medio('efectivo'), 'monto' => 12],
            ['medio_pago_id' => $this->medio('digital'), 'monto' => 18],
        ]])
            ->assertCreated()
            ->assertJsonCount(2, 'data.pago.detalle')
            ->assertJsonPath('data.pago.detalle.0.monto', 12)
            ->assertJsonPath('data.deuda', null)
            ->json('data.id');
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 88);

        $this->postJson("/api/compras/{$compra}/anular", ['motivo' => 'Se equivocó'])->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 100);
    }

    public function test_una_parte_en_efectivo_y_el_resto_al_credito(): void
    {
        $this->abrirCaja(100);
        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora'])->assertCreated()->json('data.id');

        $this->comprar(['credito' => true, 'proveedor_id' => $proveedor, 'de_caja' => true, 'pagos' => [
            ['medio_pago_id' => $this->medio('efectivo'), 'monto' => 10],
        ]])
            ->assertCreated()
            ->assertJsonPath('data.deuda.monto', 20);

        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 90);
        $this->getJson('/api/cuentas-por-pagar')->assertJsonPath('data.total', 20);
    }

    public function test_los_montos_tienen_que_cuadrar_con_la_compra(): void
    {
        $efectivo = $this->medio('efectivo');
        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora'])->assertCreated()->json('data.id');

        $this->comprar(['pagos' => [['medio_pago_id' => $efectivo, 'monto' => 10]]])
            ->assertJsonValidationErrors('pagos');
        $this->comprar(['pagos' => [['medio_pago_id' => $efectivo, 'monto' => 50]]])
            ->assertJsonValidationErrors('pagos');
        $this->comprar(['credito' => true, 'proveedor_id' => $proveedor, 'pagos' => [['medio_pago_id' => $efectivo, 'monto' => 30]]])
            ->assertJsonValidationErrors('pagos');

        $this->getJson('/api/compras')->assertJsonCount(0, 'data');
        $this->assertStock(0);
    }

    public function test_llega_una_parte_y_despues_el_resto(): void
    {
        $compra = $this->comprar(['por_recibir' => true])->json('data.id');
        $parte = ['referencia_externa' => 'r1', 'lineas' => [['indice' => 0, 'cantidad' => 40]]];

        $this->postJson("/api/compras/{$compra}/recibir", $parte)
            ->assertOk()
            ->assertJsonPath('data.estado', 'parcial')
            ->assertJsonPath('data.por_recibir.0.pedido', 60)
            ->assertJsonPath('data.por_recibir.0.cantidad', 20);
        // El reintento de la app no lo mete otra vez.
        $this->postJson("/api/compras/{$compra}/recibir", $parte)->assertOk();
        $this->assertStock(40);

        $this->postJson("/api/compras/{$compra}/recibir", ['lineas' => [['indice' => 0, 'cantidad' => 25]]])
            ->assertJsonValidationErrors('lineas');

        $this->postJson("/api/compras/{$compra}/recibir")
            ->assertOk()
            ->assertJsonPath('data.estado', 'recibida')
            ->assertJsonPath('data.total', 30);
        $this->assertStock(60);
    }

    public function test_cerrar_incompleta_una_compra_al_credito_baja_la_deuda(): void
    {
        $compra = $this->comprar(['por_recibir' => true, 'credito' => true, 'proveedor_id' => $this->proveedor()])->json('data.id');
        $this->postJson("/api/compras/{$compra}/recibir", ['lineas' => [['indice' => 0, 'cantidad' => 40]]])->assertOk();

        $this->postJson("/api/compras/{$compra}/finalizar", ['motivo' => 'No trajo completo'])
            ->assertOk()
            ->assertJsonPath('data.estado', 'incompleta')
            ->assertJsonPath('data.total', 20)
            ->assertJsonPath('data.no_llego.0.cantidad', 20)
            ->assertJsonPath('data.dinero.debe', 20)
            ->assertJsonPath('data.dinero.por_devolverte', 0);

        $this->getJson('/api/cuentas-por-pagar')->assertJsonPath('data.total', 20);
        $this->assertStock(40);
    }

    public function test_si_ya_estaba_pagada_el_proveedor_queda_debiendo_hasta_que_devuelve(): void
    {
        $this->abrirCaja(100);
        $compra = $this->comprar(['por_recibir' => true, 'de_caja' => true, 'medio_pago_id' => $this->medio('efectivo')])->json('data.id');
        $this->postJson("/api/compras/{$compra}/recibir", ['lineas' => [['indice' => 0, 'cantidad' => 40]]])->assertOk();

        $this->postJson("/api/compras/{$compra}/finalizar", ['motivo' => 'No trajo completo'])
            ->assertOk()
            ->assertJsonPath('data.dinero.pagado', 30)
            ->assertJsonPath('data.dinero.por_devolverte', 10);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 70);

        $plata = ['medio_pago_id' => $this->medio('efectivo'), 'a_caja' => true];
        $this->postJson("/api/compras/{$compra}/reembolso", $plata)
            ->assertOk()
            ->assertJsonPath('data.dinero.por_devolverte', 0)
            ->assertJsonPath('data.dinero.devuelto', 10);
        $this->postJson("/api/compras/{$compra}/reembolso", $plata)->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 80);
    }

    public function test_pagada_en_parte_primero_baja_la_deuda_y_el_resto_lo_devuelve(): void
    {
        $compra = $this->comprar([
            'por_recibir' => true,
            'credito' => true,
            'proveedor_id' => $this->proveedor(),
            'pagos' => [['medio_pago_id' => $this->medio('digital'), 'monto' => 25]],
        ])->json('data.id');

        // No llegó nada: se le debían 5 y se le habían pagado 25.
        $this->postJson("/api/compras/{$compra}/finalizar", ['motivo' => 'Nunca vino'])
            ->assertOk()
            ->assertJsonPath('data.total', 0)
            ->assertJsonPath('data.deuda', null)
            ->assertJsonPath('data.dinero.debe', 0)
            ->assertJsonPath('data.dinero.por_devolverte', 25);

        $this->getJson('/api/cuentas-por-pagar')->assertJsonPath('data.total', 0);
    }

    public function test_devolverle_parte_de_lo_recibido_saca_stock_y_devuelve_la_plata(): void
    {
        $this->abrirCaja(100);
        $efectivo = $this->medio('efectivo');
        $compra = $this->comprar(['de_caja' => true, 'medio_pago_id' => $efectivo])->json('data');
        $devolucion = [
            'referencia_externa' => 'd1',
            'motivo' => 'Vino vencido',
            'lineas' => [['linea_id' => $compra['devolvible'][0]['linea_id'], 'cantidad' => 10]],
            'reembolso' => ['medio_pago_id' => $efectivo, 'a_caja' => true],
        ];

        $this->postJson("/api/compras/{$compra['id']}/devolver", $devolucion)
            ->assertOk()
            ->assertJsonPath('data.total', 25)
            ->assertJsonPath('data.devolvible.0.cantidad', 50)
            ->assertJsonPath('data.dinero.devuelto', 5);
        $this->postJson("/api/compras/{$compra['id']}/devolver", $devolucion)->assertOk();

        $this->assertStock(50);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 75);

        $this->postJson("/api/compras/{$compra['id']}/anular", ['motivo' => 'Se equivocó'])
            ->assertJsonValidationErrors('compra');
    }

    public function test_no_se_devuelve_mas_de_lo_que_llego(): void
    {
        $compra = $this->comprar([])->json('data');

        $this->postJson("/api/compras/{$compra['id']}/devolver", [
            'motivo' => 'Vino vencido',
            'lineas' => [['linea_id' => $compra['devolvible'][0]['linea_id'], 'cantidad' => 61]],
        ])->assertJsonValidationErrors('lineas');

        $this->assertStock(60);
    }

    private function proveedor(): int
    {
        return $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora'])->assertCreated()->json('data.id');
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
