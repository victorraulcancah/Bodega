<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\Movimiento;
use App\Models\Producto;
use App\Models\User;
use App\Models\Venta;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

class InventarioVentasTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    /** @var array<string, mixed> arroz a granel: se compra por saco y se vende por kilo */
    private array $arroz;

    /** @var array<string, mixed> galletas: unidad y caja, con código de barras */
    private array $galletas;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->dueno = $this->usuario('dueno');
        $this->como($this->dueno);

        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->assertCreated()->json('data.id');

        $this->arroz = $this->crearProducto($categoria, 'Arroz a granel', 'kilogramo', [
            $this->presentacion('Kilo', 1, precio: 4.2),
            $this->presentacion('¼ kg', 0.25, precio: 1.2),
            $this->presentacion('½ kg', 0.5, precio: 2.2),
            $this->presentacion('½ quintal 23 kg', 23, precio: 88, compra: true),
            $this->presentacion('Saco 50 kg', 50, precio: 185, compra: true),
        ]);
        $this->galletas = $this->crearProducto($categoria, 'Galleta Soda', 'unidad', [
            $this->presentacion('Unidad', 1, precio: 0.8, codigo: '7750000000038'),
            $this->presentacion('Caja x 48', 48, precio: 34, compra: true, codigo: '7750000000045'),
        ]);

        $this->postJson('/api/compras', ['lineas' => [
            $this->linea($this->arroz, 'Saco 50 kg', 3, ['costo_unitario' => 165]),
            $this->linea($this->galletas, 'Caja x 48', 5, ['costo_unitario' => 27]),
        ]])->assertCreated()->assertJsonPath('data.total', 630);
    }

    public function test_la_compra_sube_el_stock_y_promedia_el_costo(): void
    {
        $this->assertStock($this->arroz, 150);
        $this->assertStock($this->galletas, 240);

        $this->postJson('/api/compras', ['lineas' => [
            $this->linea($this->arroz, 'Saco 50 kg', 1, ['costo_unitario' => 185]),
        ]])->assertCreated()->assertJsonPath('data.lineas.0.unidades_base', 50);

        // También se puede indicar lo pagado por toda la línea.
        $this->postJson('/api/compras/cotizar', ['lineas' => [
            $this->linea($this->galletas, 'Caja x 48', 3, ['costo_total' => 100]),
        ]])->assertOk()->assertJsonPath('data.total', 100);

        // (150 × 3.30 + 185) / 200
        $this->getJson("/api/productos/{$this->arroz['id']}")
            ->assertJsonPath('data.stock', 200)
            ->assertJsonPath('data.costo_promedio', 3.4);

        $this->getJson("/api/productos/{$this->arroz['id']}/movimientos")
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('data.0.stock_resultante', 200);
    }

    public function test_cobrar_descuenta_el_stock_y_da_vuelto_y_ganancia(): void
    {
        $this->vender([
            $this->linea($this->galletas, 'Caja x 48', 1),
            $this->suelto($this->arroz, 'medida', 0.25),
        ], ['recibido' => 50])
            ->assertCreated()
            ->assertJsonPath('data.numero_completo', 'NV-000001')
            ->assertJsonPath('data.total', 35.2)
            ->assertJsonPath('data.vuelto', 14.8)
            ->assertJsonPath('data.lineas.1.suelto', true)
            ->assertJsonPath('data.lineas.1.unidad_base', 'kilogramo')
            ->assertJsonPath('data.lineas.1.unidades_base', 0.25);

        $this->assertStock($this->galletas, 192);
        $this->assertStock($this->arroz, 149.75);
        Event::assertDispatched(StockActualizado::class);

        $this->vender([$this->linea($this->galletas, 'Unidad', 2)], ['medio_pago' => 'yape'])
            ->assertCreated()
            ->assertJsonPath('data.numero', 2);

        $this->getJson('/api/ventas')
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('resumen.cantidad', 2)
            ->assertJsonPath('resumen.total', 36.8);
    }

    public function test_cotizar_calcula_lo_suelto_sin_guardar_nada(): void
    {
        $cotizar = fn (string $modo, float $valor) => $this->postJson('/api/ventas/cotizar', [
            'lineas' => [$this->suelto($this->arroz, $modo, $valor)],
        ])->assertOk();

        $cotizar('medida', 0.25)->assertJsonPath('data.total', 1.2)->assertJsonPath('data.lineas.0.regla', 'precio de ¼ kg');
        $cotizar('chica', 300)->assertJsonPath('data.total', 1.2)
            ->assertJsonPath('data.lineas.0.regla', 'redondeado a favor del cliente');
        $cotizar('monto', 2)->assertJsonPath('data.lineas.0.unidades_base', 0.476)
            ->assertJsonPath('data.lineas.0.stock_resultante', 149.524);

        $this->assertStock($this->arroz, 150);
        $this->assertSame(0, Venta::count());
    }

    public function test_las_lineas_vuelven_en_el_orden_en_que_se_pidieron(): void
    {
        // Lo suelto antes que un empaque: la app lee cada importe por su posición.
        $lineas = [
            $this->suelto($this->arroz, 'medida', 0.25),
            $this->linea($this->galletas, 'Caja x 48', 1),
            $this->suelto($this->arroz, 'monto', 2),
        ];

        $this->postJson('/api/ventas/cotizar', ['lineas' => $lineas])
            ->assertOk()
            ->assertJsonPath('data.lineas.0.importe', 1.2)
            ->assertJsonPath('data.lineas.1.importe', 34)
            ->assertJsonPath('data.lineas.2.importe', 2);

        $this->vender($lineas, ['medio_pago' => 'yape'])
            ->assertCreated()
            ->assertJsonPath('data.lineas.0.importe', 1.2)
            ->assertJsonPath('data.lineas.1.importe', 34)
            ->assertJsonPath('data.lineas.2.importe', 2);

        // El error también señala la línea que es.
        $this->postJson('/api/ventas/cotizar', ['lineas' => [
            $this->suelto($this->arroz, 'medida', 500),
            $this->linea($this->galletas, 'Unidad', 1),
        ]])->assertJsonValidationErrors(['lineas.0']);
    }

    public function test_si_una_linea_no_alcanza_no_se_vende_ninguna(): void
    {
        // Dos sacos caben; con 60 kg sueltos más, ya no.
        $this->vender([
            $this->linea($this->galletas, 'Caja x 48', 1),
            $this->linea($this->arroz, 'Saco 50 kg', 2),
            $this->suelto($this->arroz, 'medida', 60),
        ], ['medio_pago' => 'yape'])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['lineas.2']);

        $this->assertStock($this->galletas, 240);
        $this->assertStock($this->arroz, 150);
        $this->assertSame(0, Venta::count());
        $this->assertSame(2, Movimiento::count()); // solo los de la compra
    }

    public function test_el_pago_se_revisa_antes_de_tocar_el_stock(): void
    {
        $caja = [$this->linea($this->galletas, 'Caja x 48', 1)];

        $this->vender($caja, ['recibido' => 20])->assertJsonValidationErrors(['recibido' => 'Faltan S/ 14.00.']);
        $this->vender($caja, ['medio_pago' => 'fiado'])->assertJsonValidationErrors(['cliente']);
        $this->assertStock($this->galletas, 240);

        $this->vender($caja, ['medio_pago' => 'fiado', 'cliente' => 'Rosa'])
            ->assertCreated()
            ->assertJsonPath('data.cliente', 'Rosa')
            ->assertJsonPath('data.recibido', null);
    }

    public function test_los_empaques_se_cuentan_enteros_y_las_fracciones_no_se_compran(): void
    {
        $this->vender([$this->linea($this->galletas, 'Caja x 48', 1.5)], ['medio_pago' => 'yape'])
            ->assertJsonValidationErrors(['lineas.0']);

        $this->postJson('/api/compras', ['lineas' => [
            $this->linea($this->arroz, '¼ kg', 4, ['costo_unitario' => 1]),
        ]])->assertJsonValidationErrors(['lineas.0']);
    }

    public function test_un_reintento_no_cobra_ni_compra_dos_veces(): void
    {
        $venta = [$this->linea($this->galletas, 'Caja x 48', 1)];
        $datos = ['medio_pago' => 'yape', 'referencia_externa' => 'cel-1'];

        $primera = $this->vender($venta, $datos)->assertCreated()->json('data.id');
        $this->vender($venta, $datos)->assertOk()->assertJsonPath('data.id', $primera);
        $this->assertStock($this->galletas, 192);

        $compra = ['referencia_externa' => 'cel-2', 'lineas' => [
            $this->linea($this->galletas, 'Caja x 48', 1, ['costo_unitario' => 27]),
        ]];
        $this->postJson('/api/compras', $compra)->assertCreated();
        $this->postJson('/api/compras', $compra)->assertOk();
        $this->assertStock($this->galletas, 240);
    }

    public function test_un_codigo_de_barras_lleva_a_una_sola_presentacion(): void
    {
        $caja = $this->idDe($this->galletas, 'Caja x 48');

        $this->getJson('/api/productos/codigo/7750000000045')
            ->assertOk()
            ->assertJsonPath('data.nombre', 'Galleta Soda')
            ->assertJsonPath('presentacion_id', $caja);
        $this->getJson('/api/productos/codigo/000')->assertNotFound();
        $this->getJson('/api/productos?buscar=7750000000045')->assertJsonCount(1, 'data');

        $saco = $this->idDe($this->arroz, 'Saco 50 kg');
        $this->putJson("/api/presentaciones/{$saco}/codigo", ['codigo_barras' => '7750000000045'])
            ->assertJsonValidationErrors(['codigo_barras']);
        $this->putJson("/api/presentaciones/{$saco}/codigo", ['codigo_barras' => '999'])->assertOk();
        $this->getJson('/api/productos/codigo/999')->assertJsonPath('presentacion_id', $saco);
    }

    public function test_crear_un_producto_exige_los_datos_completos(): void
    {
        $categoria = $this->arroz['categoria']['id'];
        $crear = fn (string $nombre, array $presentaciones) => $this->postJson('/api/productos', [
            'nombre' => $nombre, 'categoria_id' => $categoria, 'unidad_base' => 'unidad',
            'presentaciones' => $presentaciones,
        ]);
        $unidad = $this->presentacion('Unidad', 1, precio: 1, compra: true);

        $crear('galleta soda', [$unidad])->assertJsonValidationErrors(['nombre']);
        $crear('Sin base', [$this->presentacion('Caja', 6, precio: 5, compra: true)])
            ->assertJsonValidationErrors(['presentaciones']);
        $crear('Sin compra', [$this->presentacion('Unidad', 1, precio: 1)])
            ->assertJsonValidationErrors(['presentaciones']);
        $crear('Media caja', [$unidad, $this->presentacion('Raro', 1.5, precio: 2)])
            ->assertJsonValidationErrors(['presentaciones.1.factor']);
        $crear('Código usado', [[...$unidad, 'codigo_barras' => '7750000000038']])
            ->assertJsonValidationErrors(['presentaciones.0.codigo_barras']);
        $crear('Repetido', [
            [...$unidad, 'codigo_barras' => '1'],
            $this->presentacion('Caja', 6, precio: 5, codigo: '1'),
        ])->assertJsonValidationErrors(['presentaciones.1.codigo_barras']);

        $this->assertSame(2, Producto::count());
    }

    public function test_cada_bodega_ve_y_vende_solo_lo_suyo(): void
    {
        $this->vender([$this->linea($this->galletas, 'Unidad', 1)], ['medio_pago' => 'yape'])->assertCreated();
        $venta = Venta::first()->id;

        $this->como($this->usuario('dueno'));

        $this->getJson('/api/productos')->assertJsonCount(0, 'data');
        $this->getJson("/api/productos/{$this->galletas['id']}")->assertNotFound();
        $this->getJson('/api/productos/codigo/7750000000038')->assertNotFound();
        $this->getJson("/api/ventas/{$venta}")->assertNotFound();
        $this->getJson('/api/ventas')->assertJsonPath('resumen.cantidad', 0);
        $this->vender([$this->linea($this->galletas, 'Unidad', 1)], ['medio_pago' => 'yape'])
            ->assertJsonValidationErrors(['lineas.0.presentacion_id']);
        $this->postJson('/api/ventas/cotizar', ['lineas' => [$this->suelto($this->arroz, 'medida', 1)]])
            ->assertJsonValidationErrors(['lineas.0.producto_id']);

        // El mismo código puede usarlo otra bodega, y su numeración empieza en 1.
        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])->json('data.id');
        $suyo = $this->crearProducto($categoria, 'Galleta Soda', 'unidad', [
            $this->presentacion('Unidad', 1, precio: 1, compra: true, codigo: '7750000000038'),
        ]);
        $this->postJson('/api/compras', ['lineas' => [$this->linea($suyo, 'Unidad', 5, ['costo_unitario' => 0.5])]]);
        $this->vender([$this->linea($suyo, 'Unidad', 1)], ['medio_pago' => 'yape'])->assertJsonPath('data.numero', 1);
    }

    public function test_el_vendedor_vende_pero_no_cambia_el_catalogo_ni_compra(): void
    {
        $this->como($this->usuario('vendedor', $this->dueno->empresa));

        $this->getJson('/api/productos')->assertOk()->assertJsonCount(2, 'data');
        $this->vender([$this->linea($this->galletas, 'Unidad', 1)], ['medio_pago' => 'plin'])->assertCreated();

        $this->postJson('/api/clasificaciones', ['tipo' => 'marca', 'nombre' => 'Gloria'])->assertForbidden();
        $this->postJson('/api/productos', [])->assertForbidden();
        $this->postJson('/api/compras', [])->assertForbidden();
        $this->putJson('/api/presentaciones/'.$this->idDe($this->galletas, 'Unidad').'/codigo', ['codigo_barras' => '5'])
            ->assertForbidden();

        $this->olvidarSesion()->getJson('/api/productos')->assertUnauthorized();
    }

    public function test_las_marcas_tienen_submarcas_y_no_se_duplican(): void
    {
        $marca = $this->postJson('/api/clasificaciones', ['tipo' => 'marca', 'nombre' => 'Costeño'])
            ->assertCreated()->json('data.id');
        $this->postJson('/api/clasificaciones', ['tipo' => 'marca', 'nombre' => 'costeño'])
            ->assertOk()->assertJsonPath('data.id', $marca);
        $this->postJson('/api/clasificaciones', ['tipo' => 'marca', 'nombre' => 'Extra', 'padre_id' => $marca])
            ->assertCreated();
        // Una categoría no puede colgar de una marca.
        $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'X', 'padre_id' => $marca])
            ->assertJsonValidationErrors(['padre_id']);

        $this->getJson('/api/clasificaciones?tipo=marca')
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.hijas.0.nombre', 'Extra');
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

    /** @return array<string, mixed> */
    private function presentacion(string $nombre, float $factor, float $precio = 0, bool $compra = false, ?string $codigo = null): array
    {
        return [
            'nombre' => $nombre, 'factor' => $factor, 'se_compra' => $compra, 'se_vende' => $precio > 0,
            'precio_venta' => $precio, 'codigo_barras' => $codigo,
        ];
    }

    /** @return array<string, mixed> */
    private function crearProducto(int $categoria, string $nombre, string $unidad, array $presentaciones): array
    {
        return $this->postJson('/api/productos', [
            'nombre' => $nombre, 'categoria_id' => $categoria, 'unidad_base' => $unidad,
            'presentaciones' => $presentaciones,
        ])->assertCreated()->json('data');
    }

    private function idDe(array $producto, string $presentacion): int
    {
        return collect($producto['presentaciones'])->firstWhere('nombre', $presentacion)['id'];
    }

    /** @return array<string, mixed> */
    private function linea(array $producto, string $presentacion, float $cantidad, array $extra = []): array
    {
        return ['presentacion_id' => $this->idDe($producto, $presentacion), 'cantidad' => $cantidad, ...$extra];
    }

    /** @return array<string, mixed> */
    private function suelto(array $producto, string $modo, float $valor): array
    {
        return ['producto_id' => $producto['id'], 'suelto' => ['modo' => $modo, 'valor' => $valor]];
    }

    private function vender(array $lineas, array $pago = []): TestResponse
    {
        $medio = $this->medio($pago['medio_pago'] ?? 'efectivo');
        unset($pago['medio_pago']);

        return $this->postJson('/api/ventas', ['medio_pago_id' => $medio, ...$pago, 'lineas' => $lineas]);
    }

    /** El id del medio de pago de la bodega de quien está dentro. */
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
