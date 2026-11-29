<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Abono;
use App\Models\Empresa;
use App\Models\Producto;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/** Corregir lo que se cobró mal: ventas, cobros y pagos. */
class CorreccionesTest extends TestCase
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

        $this->postJson('/api/compras', ['lineas' => [
            [...$this->linea($this->arroz, 'Saco 50 kg', 2), 'costo_unitario' => 165],
            [...$this->linea($this->galletas, 'Caja x 48', 2), 'costo_unitario' => 24],
        ]])->assertCreated();
    }

    public function test_corregir_una_venta_ajusta_stock_caja_ganancia_y_reportes(): void
    {
        $this->abrirCaja(100);
        $venta = $this->vender([
            $this->linea($this->galletas, 'Caja x 48', 1),
            $this->linea($this->galletas, 'Unidad', 10),
        ])->assertCreated();
        $id = $venta->json('data.id');
        [$caja, $unidades] = $venta->json('data.lineas.*.id');

        $cambio = [
            'lineas' => [
                ['linea_id' => $caja],
                ['linea_id' => $unidades, 'cantidad' => 5],
                $this->linea($this->arroz, 'Kilo', 2),
            ],
            'medio_pago_id' => $this->medio('efectivo'),
            'recibido' => 50,
            'referencia_externa' => 'e-1',
        ];

        // La vista previa cuenta con lo que vuelve y no guarda nada.
        $this->postJson("/api/ventas/{$id}/cotizar", $cambio)
            ->assertOk()
            ->assertJsonPath('data.total', 46.4)
            ->assertJsonPath('data.del_turno', true)
            ->assertJsonPath('data.lineas.1.stock_resultante', 43);
        $this->assertStock($this->galletas, 38);

        $this->putJson("/api/ventas/{$id}", $cambio)
            ->assertOk()
            ->assertJsonPath('data.total', 46.4)
            ->assertJsonPath('data.vuelto', 3.6)
            ->assertJsonPath('data.ganancia', 13.3)
            ->assertJsonCount(3, 'data.lineas')
            ->assertJsonPath('data.cambios.0.total_anterior', 42)
            ->assertJsonPath('data.cambios.0.por', $this->dueno->name);
        // Un reintento no corrige dos veces.
        $this->putJson("/api/ventas/{$id}", $cambio)->assertOk()->assertJsonCount(1, 'data.cambios');

        $this->assertStock($this->galletas, 43);
        $this->assertStock($this->arroz, 98);
        $this->getJson("/api/productos/{$this->galletas['id']}")->assertJsonPath('data.costo_promedio', 0.5);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 146.4);
        $this->getJson('/api/reportes/ganancias')
            ->assertJsonPath('data.total', 46.4)
            ->assertJsonPath('data.ganancia', 13.3)
            ->assertJsonPath('data.por_producto.0.producto', 'Galleta')
            ->assertJsonPath('data.por_producto.0.unidades', 53);
        $this->getJson("/api/movimientos?producto_id={$this->galletas['id']}&tipo=correccion_venta")
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.stock_resultante', 48);

        // Anularla después devuelve solo lo que quedó.
        $this->postJson("/api/ventas/{$id}/anular", ['motivo' => 'x'])->assertOk();
        $this->assertStock($this->galletas, 96);
        $this->assertStock($this->arroz, 100);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 100);
    }

    public function test_corregir_el_medio_de_pago_en_el_mismo_turno(): void
    {
        $this->abrirCaja(100);
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)]);
        $id = $venta->json('data.id');
        $igual = ['lineas' => [['linea_id' => $venta->json('data.lineas.0.id')]]];

        // Guardar sin cambiar nada no anota una corrección.
        $this->putJson("/api/ventas/{$id}", [...$igual, 'medio_pago_id' => $this->medio('efectivo'), 'recibido' => 1000])
            ->assertOk()->assertJsonCount(0, 'data.cambios');

        $this->putJson("/api/ventas/{$id}", [...$igual, 'medio_pago_id' => $this->medio('yape')])
            ->assertOk()
            ->assertJsonPath('data.medio_pago.nombre', 'Yape')
            ->assertJsonPath('data.recibido', null)
            ->assertJsonPath('data.cambios.0.medio_anterior', 'Efectivo')
            ->assertJsonCount(1, 'data.lineas');

        $this->assertStock($this->galletas, 48);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 100)->assertJsonCount(0, 'data.movimientos');

        // Hace falta el permiso de corregir.
        $this->como($this->usuario('vendedor', $this->dueno->empresa));
        $this->putJson("/api/ventas/{$id}", [...$igual, 'medio_pago_id' => $this->medio('yape')])->assertForbidden();
    }

    public function test_una_venta_de_un_turno_cerrado_no_cambia_ese_turno(): void
    {
        $primera = $this->abrirCaja(50);
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)]);
        $id = $venta->json('data.id');
        $linea = ['lineas' => [['linea_id' => $venta->json('data.lineas.0.id')]]];
        $this->postJson('/api/caja/cerrar', ['caja_id' => $primera, 'monto_contado' => 50])->assertOk();

        $yape = [...$linea, 'medio_pago_id' => $this->medio('yape')];
        $this->postJson("/api/ventas/{$id}/cotizar", $linea)->assertJsonPath('data.del_turno', false);
        // Con la caja cerrada no se puede mover dinero, pero sí corregir el dato.
        $this->putJson("/api/ventas/{$id}", $yape)->assertJsonValidationErrors('caja');
        $this->putJson("/api/ventas/{$id}", [...$yape, 'mover_caja' => false])->assertOk();

        // El turno cerrado muestra lo que tenía al cerrarse.
        $cerrada = fn () => $this->getJson("/api/cajas/{$primera}")
            ->assertJsonPath('data.esperado', 84)
            ->assertJsonPath('data.cobros.0.nombre', 'Efectivo')
            ->assertJsonPath('data.cobros.0.total', 34);
        $cerrada();

        $this->abrirCaja(50);
        // Vuelve a efectivo y menos cosas: lo que falta entra en la caja de hoy.
        $this->putJson("/api/ventas/{$id}", [
            'lineas' => [$this->linea($this->galletas, 'Unidad', 10)],
            'medio_pago_id' => $this->medio('efectivo'), 'recibido' => 10,
        ])->assertOk()->assertJsonPath('data.total', 8);
        $this->getJson('/api/caja')
            ->assertJsonPath('data.esperado', 58)
            ->assertJsonPath('data.movimientos.0.automatico', true);
        $this->assertStock($this->galletas, 86);
        $cerrada();
    }

    public function test_lo_que_no_se_puede_corregir(): void
    {
        $venta = $this->vender([
            $this->linea($this->galletas, 'Caja x 48', 1),
            ['producto_id' => $this->arroz['id'], 'suelto' => ['modo' => 'medida', 'valor' => 0.25]],
        ])->assertCreated();
        $id = $venta->json('data.id');
        [$caja, $suelto] = $venta->json('data.lineas.*.id');
        // Se vendió con la caja cerrada: aquí no se mueve dinero.
        $pago = ['medio_pago_id' => $this->medio('efectivo'), 'recibido' => 1000, 'mover_caja' => false];
        $corregir = fn (array $lineas) => $this->putJson("/api/ventas/{$id}", [...$pago, 'lineas' => $lineas]);

        $corregir([])->assertJsonValidationErrors('lineas');
        $corregir([['linea_id' => 999]])->assertJsonValidationErrors('lineas.0');
        $corregir([['linea_id' => $caja], ['linea_id' => $caja]])->assertJsonValidationErrors('lineas.1');
        $corregir([['linea_id' => $suelto, 'cantidad' => 1]])->assertJsonValidationErrors('lineas.0');
        // Con lo que vuelve alcanza para 2 cajas, no para 3.
        $corregir([['linea_id' => $caja, 'cantidad' => 3]])->assertJsonValidationErrors('lineas.0');
        $corregir([['linea_id' => $caja, 'cantidad' => 1.5]])->assertJsonValidationErrors('lineas.0');
        $this->assertStock($this->galletas, 48);
        $this->assertStock($this->arroz, 99.75);

        $rol = $this->postJson('/api/roles', ['nombre' => 'Cajero', 'permisos' => ['ventas.crear', 'ventas.editar']])
            ->json('data.id');
        $cajero = User::factory()->create([
            'empresa_id' => $this->dueno->empresa_id, 'rol' => 'vendedor', 'rol_id' => $rol,
        ]);
        $rebaja = [['linea_id' => $caja, 'precio' => 30], ['linea_id' => $suelto]];
        $this->como($cajero);
        $corregir($rebaja)->assertJsonValidationErrors('precio');
        $this->como($this->dueno);
        $corregir($rebaja)->assertOk()->assertJsonPath('data.lineas.1.importe', 30);

        $this->postJson("/api/ventas/{$id}/anular", ['motivo' => 'x'])->assertOk();
        $corregir($rebaja)->assertJsonValidationErrors('venta');
    }

    public function test_lo_fiado_con_cobros_no_baja_de_lo_cobrado(): void
    {
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)], 'fiado', ['cliente' => 'Rosa']);
        $id = $venta->json('data.id');
        $linea = $venta->json('data.lineas.0.id');
        $cliente = $venta->json('data.cliente_id');
        $this->postJson('/api/cuentas-por-cobrar/cobros', [
            'contacto_id' => $cliente, 'monto' => 10, 'medio_pago_id' => $this->medio('yape'),
        ])->assertOk();
        $fiado = ['medio_pago_id' => $this->medio('fiado')];
        $corregir = fn (array $datos) => $this->putJson("/api/ventas/{$id}", $datos);

        $corregir([...$fiado, 'lineas' => [$this->linea($this->galletas, 'Unidad', 10)]])
            ->assertJsonValidationErrors('venta');
        $corregir(['medio_pago_id' => $this->medio('efectivo'), 'recibido' => 100, 'lineas' => [['linea_id' => $linea]]])
            ->assertJsonValidationErrors('venta');
        $corregir([...$fiado, 'cliente' => 'Pedro', 'lineas' => [['linea_id' => $linea]]])
            ->assertJsonValidationErrors('venta');
        // Sin decir el cliente sigue el que estaba.
        $corregir([...$fiado, 'lineas' => [['linea_id' => $linea, 'cantidad' => 2]]])
            ->assertOk()
            ->assertJsonPath('data.cliente', 'Rosa')
            ->assertJsonPath('data.cliente_id', $cliente)
            ->assertJsonPath('data.pagado', 10);
        $this->getJson('/api/cuentas-por-cobrar')->assertJsonPath('data.total', 58);
    }

    public function test_un_cobro_que_saldo_la_cuenta_se_ve_se_cambia_y_se_anula(): void
    {
        $this->abrirCaja(0);
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)], 'fiado', ['cliente' => 'Rosa']);
        $id = $venta->json('data.id');
        $this->postJson('/api/cuentas-por-cobrar/cobros', [
            'contacto_id' => $venta->json('data.cliente_id'), 'monto' => 34, 'medio_pago_id' => $this->medio('efectivo'),
        ])->assertOk()->assertJsonCount(0, 'data.cuentas');

        $abono = $this->getJson('/api/cuentas-por-cobrar?estado=pagadas')
            ->assertOk()
            ->assertJsonPath('data.total', 34)
            ->assertJsonPath('data.cuentas.0.contacto.nombre', 'Rosa')
            ->assertJsonPath('data.cuentas.0.documentos.0.saldo', 0)
            ->assertJsonPath('data.cuentas.0.documentos.0.abonos.0.del_turno', true)
            ->assertJsonPath('data.cuentas.0.documentos.0.abonos.0.en_efectivo', true)
            ->json('data.cuentas.0.documentos.0.abonos.0.id');
        $this->postJson("/api/ventas/{$id}/anular", ['motivo' => 'x'])->assertJsonValidationErrors('venta');

        $cambio = ['monto' => 20, 'medio_pago_id' => $this->medio('efectivo'), 'referencia_externa' => 'a-1'];
        $this->putJson("/api/abonos/{$abono}", [...$cambio, 'monto' => 40])->assertJsonValidationErrors('monto');
        $this->putJson("/api/abonos/{$abono}", [...$cambio, 'medio_pago_id' => $this->medio('fiado')])
            ->assertJsonValidationErrors('medio_pago_id');
        $this->putJson("/api/abonos/{$abono}", $cambio)->assertOk()->assertJsonPath('data.total', 14);
        $this->putJson("/api/abonos/{$abono}", $cambio)->assertOk()->assertJsonPath('data.total', 14);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 20);
        $this->putJson("/api/abonos/{$abono}", [...$cambio, 'referencia_externa' => 'a-2'])
            ->assertJsonValidationErrors('abono');

        // Era Yape, no efectivo: sale de la caja.
        $nuevo = $this->getJson('/api/cuentas-por-cobrar')->json('data.cuentas.0.documentos.0.abonos.0.id');
        $this->putJson("/api/abonos/{$nuevo}", ['monto' => 34, 'medio_pago_id' => $this->medio('yape')])
            ->assertOk()->assertJsonPath('data.total', 0);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 0);

        $ultimo = $this->getJson('/api/cuentas-por-cobrar?estado=pagadas')
            ->json('data.cuentas.0.documentos.0.abonos.0.id');
        $this->postJson("/api/abonos/{$ultimo}/anular")->assertOk()->assertJsonPath('data.total', 34);
        $this->postJson("/api/ventas/{$id}/anular", ['motivo' => 'x'])->assertOk();
    }

    public function test_corregir_un_cobro_de_un_turno_cerrado(): void
    {
        $primera = $this->abrirCaja(0);
        $venta = $this->vender([$this->linea($this->galletas, 'Caja x 48', 1)], 'fiado', ['cliente' => 'Rosa']);
        $this->postJson('/api/cuentas-por-cobrar/cobros', [
            'contacto_id' => $venta->json('data.cliente_id'), 'monto' => 34, 'medio_pago_id' => $this->medio('efectivo'),
        ])->assertOk();
        $this->postJson('/api/caja/cerrar', ['caja_id' => $primera, 'monto_contado' => 30])->assertOk();
        $abono = fn () => $this->getJson('/api/cuentas-por-cobrar?estado=pagadas')
            ->json('data.cuentas.0.documentos.0.abonos.0.id')
            ?? $this->getJson('/api/cuentas-por-cobrar')->json('data.cuentas.0.documentos.0.abonos.0.id');
        $efectivo = $this->medio('efectivo');
        $id = $abono();

        $this->putJson("/api/abonos/{$id}", ['monto' => 30, 'medio_pago_id' => $efectivo])
            ->assertJsonValidationErrors('caja');
        // Solo estaba mal anotado: no se mueve dinero.
        $this->putJson("/api/abonos/{$id}", ['monto' => 30, 'medio_pago_id' => $efectivo, 'mover_caja' => false])
            ->assertOk()->assertJsonPath('data.total', 4);
        $this->getJson("/api/cajas/{$primera}")->assertJsonPath('data.esperado', 34);

        $this->abrirCaja(30);
        $this->getJson('/api/cuentas-por-cobrar')
            ->assertJsonPath('data.cuentas.0.documentos.0.abonos.0.del_turno', false);
        $this->putJson("/api/abonos/{$abono()}", ['monto' => 25, 'medio_pago_id' => $efectivo])->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 25);
        $this->getJson("/api/cajas/{$primera}")->assertJsonPath('data.esperado', 34);

        // Anularlo devuelve todo lo cobrado.
        $this->postJson("/api/abonos/{$abono()}/anular")->assertOk()->assertJsonPath('data.total', 34);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 0);
    }

    public function test_corregir_un_pago_a_un_proveedor(): void
    {
        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Gas Norte'])->json('data.id');
        $this->postJson('/api/cuentas-por-pagar/deudas', [
            'proveedor_id' => $proveedor, 'concepto' => 'Balón de gas', 'monto' => 30,
        ])->assertCreated();
        $this->abrirCaja(50);
        $efectivo = $this->medio('efectivo');
        $this->postJson('/api/cuentas-por-pagar/pagos', [
            'contacto_id' => $proveedor, 'monto' => 30, 'medio_pago_id' => $efectivo, 'de_caja' => true,
        ])->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 20);

        $pagado = fn () => $this->getJson('/api/cuentas-por-pagar?estado=pagadas')
            ->json('data.cuentas.0.documentos.0.abonos.0.id')
            ?? $this->getJson('/api/cuentas-por-pagar')->json('data.cuentas.0.documentos.0.abonos.0.id');

        $this->putJson("/api/abonos/{$pagado()}", ['monto' => 10, 'medio_pago_id' => $efectivo])
            ->assertOk()->assertJsonPath('data.total', 20);
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 40);
        // En realidad no salió de la caja.
        $this->putJson("/api/abonos/{$pagado()}", ['monto' => 10, 'medio_pago_id' => $efectivo, 'de_caja' => false])
            ->assertOk();
        $this->getJson('/api/caja')->assertJsonPath('data.esperado', 50);

        $this->como($this->usuario('vendedor', $this->dueno->empresa));
        $this->putJson("/api/abonos/{$this->ultimoAbono()}", ['monto' => 5, 'medio_pago_id' => $efectivo])
            ->assertForbidden();
    }

    private function ultimoAbono(): int
    {
        return Abono::withoutGlobalScopes()->max('id');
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

    private function linea(array $producto, string $presentacion, float $cantidad): array
    {
        return [
            'presentacion_id' => collect($producto['presentaciones'])->firstWhere('nombre', $presentacion)['id'],
            'cantidad' => $cantidad,
        ];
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
