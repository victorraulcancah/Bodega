<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\Producto;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/** Anular, editar y borrar; clientes, proveedores, cuentas, almacén y reportes. */
class OperacionesTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    /** @var array<string, mixed> por kilo: Kilo, ¼ kg y Saco 50 kg */
    private array $arroz;

    /** @var array<string, mixed> por unidad: Unidad y Caja x 48 */
    private array $galletas;

    private int $categoria;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->dueno = $this->usuario('dueno');
        $this->como($this->dueno);

        $this->categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->json('data.id');
        $this->arroz = $this->producto('Arroz a granel', 'kilogramo', [['Kilo', 1, 4.2], ['¼ kg', 0.25, 1.2], ['Saco 50 kg', 50, 185]]);
        $this->galletas = $this->producto('Galleta', 'unidad', [['Unidad', 1, 0.8], ['Caja x 48', 48, 34]]);

        $this->comprar([$this->linea($this->arroz, 'Saco 50 kg', 2, 165), $this->linea($this->galletas, 'Caja x 48', 2, 24)])
            ->assertCreated();
    }

    public function test_anular_una_venta_devuelve_stock_costo_y_efectivo(): void
    {
        $this->abrirCaja(100);
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)])->assertCreated()->json('data.id');
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 134);

        $this->postJson("/api/ventas/{$venta}/anular", [])->assertJsonValidationErrors('motivo');
        $this->postJson("/api/ventas/{$venta}/anular", ['motivo' => 'Se equivocó'])
            ->assertOk()
            ->assertJsonPath('data.anulada.motivo', 'Se equivocó');
        // Repetirlo no devuelve dos veces.
        $this->postJson("/api/ventas/{$venta}/anular", ['motivo' => 'Se equivocó'])->assertOk();

        $this->assertStock($this->galletas, 96);
        $this->getJson("/api/productos/{$this->galletas['id']}")->assertJsonPath('data.costo_promedio', 0.5);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 100);
        $this->getJson('/api/ventas')
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('resumen.cantidad', 0)
            ->assertJsonPath('resumen.total', 0);
        // Las líneas de la venta siguen siendo las vendidas; la vuelta va al kardex.
        $this->getJson("/api/ventas/{$venta}")->assertJsonCount(1, 'data.lineas');
        $this->getJson("/api/movimientos?producto_id={$this->galletas['id']}&tipo=anulacion_venta")
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.stock_resultante', 96);
    }

    public function test_anular_una_venta_de_un_turno_cerrado_saca_el_dinero_del_actual(): void
    {
        $this->abrirCaja(50);
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)])->json('data.id');
        $primera = $this->getJson('/api/caja')->json('data.id');
        $this->postJson('/api/caja/cerrar', ['caja_id' => $primera, 'monto_contado' => 84])->assertOk();

        $this->postJson("/api/ventas/{$venta}/anular", ['motivo' => 'Devolvió'])->assertJsonValidationErrors('caja');
        $this->assertStock($this->galletas, 48);

        $this->abrirCaja(84);
        $this->postJson("/api/ventas/{$venta}/anular", ['motivo' => 'Devolvió'])->assertOk();

        // El turno cerrado queda como se contó.
        $this->getJson("/api/cajas/{$primera}")->assertJsonPath('data.esperado', 84);
        $actual = $this->getJson('/api/caja')
            ->assertJsonPath('data.esperado', 50)
            ->assertJsonPath('data.movimientos.0.automatico', true);

        // Lo que anotó el sistema no se borra a mano.
        $this->postJson("/api/caja/movimientos/{$actual->json('data.movimientos.0.id')}/anular")
            ->assertJsonValidationErrors('movimiento');
    }

    public function test_un_ingreso_o_egreso_mal_anotado_se_anula(): void
    {
        $caja = $this->abrirCaja(20);
        $movimiento = $this->postJson('/api/caja/movimientos', [
            'caja_id' => $caja, 'tipo' => 'egreso', 'monto' => 15, 'motivo' => 'Hielo',
        ])->assertJsonPath('data.esperado', 5)->json('data.movimientos.0.id');

        $this->postJson("/api/caja/movimientos/{$movimiento}/anular")
            ->assertOk()
            ->assertJsonPath('data.esperado', 20)
            ->assertJsonPath('data.egresos', 0)
            ->assertJsonPath('data.movimientos.0.anulado', true);
    }

    public function test_lo_fiado_se_cobra_desde_lo_mas_antiguo(): void
    {
        $this->abrirCaja(0);
        $primera = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)], 'fiado', ['cliente' => 'Rosa'])->json('data.id');
        $this->vender([$this->linea($this->galletas, 'Unidad', 10)], 'fiado', ['cliente' => 'rosa'])->assertCreated();

        $cuentas = $this->getJson('/api/cuentas-por-cobrar')
            ->assertJsonCount(1, 'data.cuentas')
            ->assertJsonPath('data.total', 42)
            ->assertJsonPath('data.cuentas.0.contacto.nombre', 'Rosa');
        $cliente = $cuentas->json('data.cuentas.0.contacto.id');
        $cobro = ['contacto_id' => $cliente, 'monto' => 36, 'medio_pago_id' => $this->medio('efectivo'), 'referencia_externa' => 'c-1'];

        $this->postJson('/api/cuentas-por-cobrar/cobros', [...$cobro, 'monto' => 50])->assertJsonValidationErrors('monto');
        $this->postJson('/api/cuentas-por-cobrar/cobros', [...$cobro, 'medio_pago_id' => $this->medio('fiado')])
            ->assertJsonValidationErrors('medio_pago_id');

        $respuesta = $this->postJson('/api/cuentas-por-cobrar/cobros', $cobro)
            ->assertOk()
            ->assertJsonPath('data.total', 6)
            ->assertJsonCount(1, 'data.cuentas.0.documentos');
        $this->postJson('/api/cuentas-por-cobrar/cobros', $cobro)->assertJsonPath('data.total', 6);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 36);

        // La venta con cobros no se anula hasta anularlos.
        $this->postJson("/api/ventas/{$primera}/anular", ['motivo' => 'x'])->assertJsonValidationErrors('venta');
        $this->getJson("/api/ventas/{$primera}")->assertJsonPath('data.pagado', 34);

        $abono = $respuesta->json('data.cuentas.0.documentos.0.abonos.0.id');
        $this->postJson("/api/abonos/{$abono}/anular")->assertOk()->assertJsonPath('data.total', 8);
        // La segunda venta ya no debía nada más: 2 de sus 8 siguen cobrados.
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 34);
    }

    public function test_comprar_al_credito_queda_por_pagar_y_se_anula_en_orden(): void
    {
        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora Sur', 'documento' => '20111111111'])
            ->assertCreated()->json('data.id');
        $lineas = [$this->linea($this->galletas, 'Caja x 48', 1, 30)];

        $this->postJson('/api/compras', ['lineas' => $lineas, 'credito' => true])->assertJsonValidationErrors('proveedor_id');
        $compra = $this->postJson('/api/compras', [
            'lineas' => $lineas, 'proveedor_id' => $proveedor, 'credito' => true,
            'vence' => today()->addDays(15)->toDateString(),
        ])->assertCreated()
            ->assertJsonPath('data.proveedor', 'Distribuidora Sur')
            ->assertJsonPath('data.deuda.monto', 30)
            ->json('data.id');
        $this->assertStock($this->galletas, 144);

        $pago = ['contacto_id' => $proveedor, 'monto' => 10, 'medio_pago_id' => $this->medio('efectivo'), 'de_caja' => true];
        $this->postJson('/api/cuentas-por-pagar/pagos', $pago)->assertJsonValidationErrors('de_caja');
        $this->abrirCaja(25);
        $respuesta = $this->postJson('/api/cuentas-por-pagar/pagos', $pago)
            ->assertOk()->assertJsonPath('data.total', 20);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 15);

        $this->postJson("/api/compras/{$compra}/anular", ['motivo' => 'Llegó mal'])->assertJsonValidationErrors('compra');
        $this->postJson("/api/abonos/{$respuesta->json('data.cuentas.0.documentos.0.abonos.0.id')}/anular")->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 25);

        $this->postJson("/api/compras/{$compra}/anular", ['motivo' => 'Llegó mal'])
            ->assertOk()->assertJsonPath('data.anulada.motivo', 'Llegó mal');

        $this->assertStock($this->galletas, 96);
        // El promedio vuelve al de antes, salvo el redondeo del sexto decimal.
        $this->assertEqualsWithDelta(
            0.5,
            Producto::withoutGlobalScopes()->find($this->galletas['id'])->costo_promedio,
            0.00001,
        );
        $this->getJson('/api/cuentas-por-pagar')->assertJsonPath('data.total', 0);
    }

    public function test_no_se_anula_una_compra_que_ya_se_vendio(): void
    {
        $compra = $this->comprar([$this->linea($this->galletas, 'Caja x 48', 1, 24)])->json('data.id');
        $this->vender([$this->linea($this->galletas, 'Caja x 48', 3)])->assertCreated();

        $this->postJson("/api/compras/{$compra}/anular", ['motivo' => 'x'])->assertJsonValidationErrors('compra');
        $this->assertStock($this->galletas, 0);
    }

    public function test_una_deuda_anotada_a_mano_se_paga_o_se_borra(): void
    {
        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Gas Norte'])->json('data.id');
        $deuda = $this->postJson('/api/cuentas-por-pagar/deudas', [
            'proveedor_id' => $proveedor, 'concepto' => 'Balón de gas', 'monto' => 45,
        ])->assertCreated()->assertJsonPath('data.cuentas.0.documentos.0.manual', true)
            ->json('data.cuentas.0.documentos.0.id');

        // Sin tocar la caja.
        $this->postJson('/api/cuentas-por-pagar/pagos', [
            'contacto_id' => $proveedor, 'monto' => 5, 'medio_pago_id' => $this->medio('yape'),
        ])->assertOk();
        $this->deleteJson("/api/cuentas-por-pagar/deudas/{$deuda}")->assertJsonValidationErrors('deuda');

        $otra = $this->postJson('/api/cuentas-por-pagar/deudas', [
            'proveedor_id' => $proveedor, 'concepto' => 'Error', 'monto' => 1,
        ])->json('data.cuentas.0.documentos.1.id');
        $this->deleteJson("/api/cuentas-por-pagar/deudas/{$otra}")->assertOk()->assertJsonPath('data.total', 40);
    }

    public function test_clientes_y_proveedores_se_editan_y_borran(): void
    {
        $ana = $this->postJson('/api/clientes', ['nombre' => 'Ana', 'documento' => '45678912'])
            ->assertCreated()->json('data.id');
        $this->postJson('/api/clientes', ['nombre' => 'Otra', 'documento' => '45678912'])
            ->assertJsonValidationErrors('documento');

        $this->putJson("/api/clientes/{$ana}", ['nombre' => 'Ana Ruiz', 'telefono' => '999888777'])
            ->assertOk()->assertJsonPath('data.nombre', 'Ana Ruiz');
        $this->getJson('/api/clientes?buscar=999')->assertJsonCount(1, 'data');
        $this->getJson('/api/proveedores')->assertJsonCount(0, 'data');
        $this->putJson("/api/proveedores/{$ana}", ['nombre' => 'x'])->assertNotFound();

        // Con historial se oculta; sin él se borra.
        $this->vender([$this->linea($this->galletas, 'Unidad', 1)], 'fiado', ['cliente_id' => $ana])
            ->assertCreated()->assertJsonPath('data.cliente', 'Ana Ruiz');
        $this->deleteJson("/api/clientes/{$ana}")->assertNoContent();
        $this->getJson('/api/clientes')->assertJsonCount(0, 'data');
        $this->getJson('/api/cuentas-por-cobrar')->assertJsonPath('data.cuentas.0.contacto.nombre', 'Ana Ruiz');

        $this->como($this->usuario('vendedor', $this->dueno->empresa));
        $this->getJson('/api/clientes')->assertOk();
        $this->postJson('/api/clientes', ['nombre' => 'x'])->assertForbidden();

        $this->como($this->usuario('dueno'));
        $this->putJson("/api/clientes/{$ana}", ['nombre' => 'x'])->assertNotFound();
    }

    public function test_editar_un_producto_cambia_sus_presentaciones(): void
    {
        $ruta = "/api/productos/{$this->galletas['id']}";
        $datos = [
            'nombre' => 'Galleta Soda', 'categoria_id' => $this->categoria, 'unidad_base' => 'unidad',
            'presentaciones' => [
                ['id' => $this->idDe($this->galletas, 'Unidad'), 'nombre' => 'Unidad', 'factor' => 1,
                    'precio_venta' => 1, 'se_vende' => true, 'se_compra' => false, 'codigo_barras' => '775'],
                ['nombre' => 'Fardo x 6', 'factor' => 6, 'precio_venta' => 5, 'se_vende' => true, 'se_compra' => true],
            ],
        ];

        $this->putJson($ruta, $datos)
            ->assertOk()
            ->assertJsonPath('data.nombre', 'Galleta Soda')
            ->assertJsonCount(2, 'data.presentaciones')
            ->assertJsonPath('data.presentaciones.0.precio_venta', 1)
            ->assertJsonPath('data.presentaciones.1.nombre', 'Fardo x 6');
        // Guardar otra vez con su propio código no choca consigo mismo.
        $this->putJson($ruta, $datos)->assertOk();
        $this->assertStock($this->galletas, 96);

        $this->putJson($ruta, [...$datos, 'unidad_base' => 'kilogramo'])->assertJsonValidationErrors('unidad_base');
        $this->putJson($ruta, [...$datos, 'nombre' => 'Arroz a granel'])->assertJsonValidationErrors('nombre');
        $datos['presentaciones'][0]['id'] = $this->idDe($this->arroz, 'Kilo');
        $this->putJson($ruta, $datos)->assertJsonValidationErrors('presentaciones.0.id');

        $this->putJson('/api/presentaciones/'.$this->idDe($this->arroz, 'Kilo').'/precio', ['precio_venta' => 4.5])
            ->assertOk()->assertJsonPath('data.presentaciones.1.precio_venta', 4.5);
    }

    public function test_ajustar_el_stock_y_eliminar_el_producto(): void
    {
        $id = $this->galletas['id'];
        $this->deleteJson("/api/productos/{$id}")->assertJsonValidationErrors('producto');

        $this->postJson("/api/productos/{$id}/ajustes", ['stock' => 90.5, 'motivo' => 'x'])->assertJsonValidationErrors('stock');
        $this->postJson("/api/productos/{$id}/ajustes", ['stock' => 96, 'motivo' => 'x'])->assertJsonValidationErrors('stock');
        $this->postJson("/api/productos/{$id}/ajustes", ['stock' => 0, 'motivo' => 'Se malogró'])
            ->assertOk()->assertJsonPath('data.stock', 0);
        $this->getJson('/api/movimientos?tipo=ajuste')
            ->assertJsonPath('data.0.unidades_base', -96)
            ->assertJsonPath('data.0.motivo', 'Se malogró');
        $this->getJson('/api/almacen/resumen')
            ->assertJsonPath('data.productos', 2)
            ->assertJsonPath('data.sin_stock', 1)
            ->assertJsonPath('data.valor', 330);

        $this->deleteJson("/api/productos/{$id}")->assertNoContent();
        $this->getJson('/api/productos')->assertJsonCount(1, 'data');
        $this->vender([$this->linea($this->galletas, 'Unidad', 1)])->assertJsonValidationErrors('lineas.0');
        // El nombre queda libre; el que nunca se movió se borra del todo.
        $nuevo = $this->producto('Galleta', 'unidad', [['Unidad', 1, 0.8], ['Caja x 48', 48, 34]]);
        $this->deleteJson("/api/productos/{$nuevo['id']}")->assertNoContent();
        $this->assertNull(Producto::withoutGlobalScopes()->find($nuevo['id']));
    }

    public function test_categorias_y_medios_de_pago_se_borran_si_no_se_usan(): void
    {
        $vacia = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Bebidas'])->json('data.id');

        $this->putJson("/api/clasificaciones/{$vacia}", ['nombre' => 'abarrotes'])->assertJsonValidationErrors('nombre');
        $this->putJson("/api/clasificaciones/{$vacia}", ['nombre' => 'Gaseosas'])->assertJsonPath('data.nombre', 'Gaseosas');
        $this->deleteJson("/api/clasificaciones/{$vacia}")->assertNoContent();
        $this->deleteJson("/api/clasificaciones/{$this->categoria}")->assertJsonValidationErrors('clasificacion');

        $this->vender([$this->linea($this->galletas, 'Unidad', 1)], 'yape')->assertCreated();
        $this->deleteJson('/api/medios-pago/'.$this->medio('yape'))->assertJsonValidationErrors('medio');
        $this->deleteJson('/api/medios-pago/'.$this->medio('efectivo'))->assertJsonValidationErrors('medio');
        $this->deleteJson('/api/medios-pago/'.$this->medio('plin'))->assertNoContent();
    }

    public function test_los_reportes_no_cuentan_lo_anulado(): void
    {
        $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)])->assertCreated();
        $anulada = $this->vender([$this->linea($this->arroz, 'Saco 50 kg', 1)])->json('data.id');
        $this->vender([$this->linea($this->galletas, 'Unidad', 10)], 'fiado', ['cliente' => 'Rosa']);
        $this->postJson("/api/ventas/{$anulada}/anular", ['motivo' => 'x'])->assertOk();

        // Caja 34 − 24 de costo, más 10 unidades a 0.80 que costaron 0.50.
        $this->getJson('/api/reportes/ganancias')
            ->assertOk()
            ->assertJsonPath('data.cantidad', 2)
            ->assertJsonPath('data.total', 42)
            ->assertJsonPath('data.ganancia', 13)
            ->assertJsonPath('data.costo', 29)
            ->assertJsonCount(1, 'data.por_producto')
            ->assertJsonCount(1, 'data.por_dia');

        $this->getJson('/api/reportes/dashboard')
            ->assertOk()
            ->assertJsonPath('data.ventas_hoy', 42)
            ->assertJsonPath('data.compras_hoy', 378)
            ->assertJsonPath('data.por_cobrar', 8)
            ->assertJsonPath('data.en_caja', null)
            ->assertJsonCount(7, 'data.semana')
            ->assertJsonPath('data.semana.6.total', 42)
            ->assertJsonPath('data.mas_vendidos.0.producto', 'Galleta');

        // Un vendedor sin rol no ve ganancias, compras ni deudas.
        $this->como($this->usuario('vendedor', $this->dueno->empresa));
        $this->getJson('/api/reportes/ganancias')->assertForbidden();
        $this->getJson('/api/reportes/dashboard')
            ->assertJsonPath('data.ventas_hoy', 42)
            ->assertJsonPath('data.ganancia_hoy', null)
            ->assertJsonPath('data.compras_hoy', null)
            ->assertJsonPath('data.por_cobrar', null);
        $this->postJson("/api/ventas/{$anulada}/anular", ['motivo' => 'x'])->assertForbidden();
        $this->deleteJson("/api/productos/{$this->arroz['id']}")->assertForbidden();
    }

    public function test_la_nota_de_venta_se_imprime_en_ticket_y_a4(): void
    {
        $venta = $this->vender([
            $this->linea($this->galletas, 'Caja x 48', 1),
            ['producto_id' => $this->arroz['id'], 'suelto' => ['modo' => 'medida', 'valor' => 0.25]],
        ])->json('data.id');

        foreach (['ticket', 'a4'] as $formato) {
            $pdf = $this->get("/api/ventas/{$venta}/pdf?formato={$formato}")
                ->assertOk()->assertHeader('Content-Type', 'application/pdf')->getContent();

            $this->assertStringStartsWith('%PDF', $pdf);
            $this->assertSame(1, preg_match_all('/\/Type\s*\/Page[^s]/', $pdf), "El {$formato} debe ocupar una página.");
        }

        $this->como($this->usuario('dueno'));
        $this->get("/api/ventas/{$venta}/pdf")->assertNotFound();
    }

    public function test_la_app_recibe_como_escuchar_solo_su_canal(): void
    {
        config([
            'broadcasting.default' => 'reverb',
            'broadcasting.connections.reverb.key' => 'clave-publica',
            'broadcasting.connections.reverb.options.port' => 8085,
            'broadcasting.connections.reverb.options.scheme' => 'http',
        ]);

        $this->getJson('/api/tiempo-real')
            ->assertOk()
            ->assertJsonPath('data.clave', 'clave-publica')
            ->assertJsonPath('data.puerto', 8085)
            ->assertJsonPath('data.seguro', false)
            ->assertJsonPath('data.canal', "private-empresa.{$this->dueno->empresa_id}")
            ->assertJsonMissingPath('data.secret');

        config(['broadcasting.default' => 'null']);
        $this->getJson('/api/tiempo-real')->assertJsonPath('data', null);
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

    /** @param array<int, array{string, float, float}> $presentaciones nombre, factor y precio */
    private function producto(string $nombre, string $unidad, array $presentaciones): array
    {
        return $this->postJson('/api/productos', [
            'nombre' => $nombre, 'categoria_id' => $this->categoria, 'unidad_base' => $unidad,
            'presentaciones' => array_map(fn (array $p) => [
                'nombre' => $p[0], 'factor' => $p[1], 'precio_venta' => $p[2],
                'se_compra' => $p[1] > 1, 'se_vende' => true,
            ], $presentaciones),
        ])->assertCreated()->json('data');
    }

    private function idDe(array $producto, string $presentacion): int
    {
        return collect($producto['presentaciones'])->firstWhere('nombre', $presentacion)['id'];
    }

    private function linea(array $producto, string $presentacion, float $cantidad, ?float $costo = null): array
    {
        return [
            'presentacion_id' => $this->idDe($producto, $presentacion),
            'cantidad' => $cantidad,
            ...($costo === null ? [] : ['costo_unitario' => $costo]),
        ];
    }

    private function comprar(array $lineas): TestResponse
    {
        return $this->postJson('/api/compras', ['lineas' => $lineas]);
    }

    private function vender(array $lineas, string $medio = 'efectivo', array $extra = []): TestResponse
    {
        return $this->postJson('/api/ventas', [
            'medio_pago_id' => $this->medio($medio), 'recibido' => 1000, 'lineas' => $lineas, ...$extra,
        ]);
    }

    private function abrirCaja(float $monto): int
    {
        return $this->postJson('/api/caja/abrir', ['monto_apertura' => $monto])->assertCreated()->json('data.id');
    }

    private function medio(string $nombre): int
    {
        return collect($this->getJson('/api/medios-pago')->json('data'))
            ->first(fn (array $m) => strcasecmp($m['nombre'], $nombre) === 0)['id'];
    }

    private function assertStock(array $producto, float $stock): void
    {
        $this->assertEqualsWithDelta($stock, Producto::withoutGlobalScopes()->find($producto['id'])->stock, 0.0001);
    }
}
