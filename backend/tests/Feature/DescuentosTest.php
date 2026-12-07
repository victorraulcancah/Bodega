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

/** Descuentos por línea y por venta, y productos regalados. */
class DescuentosTest extends TestCase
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

    public function test_el_descuento_por_linea_baja_lo_cobrado_y_la_ganancia(): void
    {
        $lineas = [
            [...$this->linea($this->galletas, 'Caja x 48', 1), 'descuento' => ['tipo' => 'porcentaje', 'valor' => 10]],
            [...$this->linea($this->galletas, 'Unidad', 10), 'descuento' => ['tipo' => 'monto', 'valor' => 2]],
        ];

        $this->postJson('/api/ventas/cotizar', ['lineas' => $lineas])
            ->assertOk()
            ->assertJsonPath('data.total', 36.6)
            ->assertJsonPath('data.subtotal', 42)
            ->assertJsonPath('data.descuento', 5.4)
            ->assertJsonPath('data.lineas.0.importe', 30.6)
            ->assertJsonPath('data.lineas.0.descuento', 3.4);
        $this->assertStock($this->galletas, 96);

        $this->vender($lineas)
            ->assertCreated()
            ->assertJsonPath('data.total', 36.6)
            ->assertJsonPath('data.subtotal', 42)
            ->assertJsonPath('data.descuento', 5.4)
            ->assertJsonPath('data.regalos', 0)
            // 30.6 − 24 de costo y 6 − 5 de costo.
            ->assertJsonPath('data.ganancia', 7.6)
            ->assertJsonPath('data.lineas.0.descuento', 3.4)
            ->assertJsonPath('data.lineas.0.regalo', false);
        $this->assertStock($this->galletas, 38);
    }

    public function test_el_descuento_a_toda_la_venta_se_reparte_entre_las_lineas(): void
    {
        $lineas = [$this->linea($this->galletas, 'Caja x 48', 1), $this->linea($this->galletas, 'Unidad', 10)];

        $this->postJson('/api/ventas/cotizar', ['lineas' => $lineas, 'descuento' => ['tipo' => 'monto', 'valor' => 5]])
            ->assertJsonPath('data.total', 37);
        $this->postJson('/api/ventas/cotizar', ['lineas' => $lineas, 'descuento' => ['tipo' => 'monto', 'valor' => 42]])
            ->assertJsonValidationErrors('descuento');
        $this->postJson('/api/ventas/cotizar', ['lineas' => $lineas, 'descuento' => ['tipo' => 'porcentaje', 'valor' => 100]])
            ->assertJsonValidationErrors('descuento');
        $venta = $this->vender($lineas, 'efectivo', ['descuento' => ['tipo' => 'porcentaje', 'valor' => 10]])
            ->assertCreated()
            ->assertJsonPath('data.total', 37.8)
            ->assertJsonPath('data.subtotal', 42)
            ->assertJsonPath('data.descuento', 4.2);

        // Cada línea lleva su parte y suman lo mismo.
        $this->assertEqualsWithDelta(30.6, $venta->json('data.lineas.0.importe'), 0.001);
        $this->assertEqualsWithDelta(7.2, $venta->json('data.lineas.1.importe'), 0.001);
        $this->assertEqualsWithDelta(4.2, array_sum($venta->json('data.lineas.*.descuento')), 0.001);

    }

    public function test_lo_regalado_no_se_cobra_pero_sale_del_stock_y_cuesta(): void
    {
        $this->vender([
            $this->linea($this->galletas, 'Caja x 48', 1),
            [...$this->linea($this->galletas, 'Unidad', 2), 'regalo' => true],
        ])
            ->assertCreated()
            ->assertJsonPath('data.total', 34)
            ->assertJsonPath('data.regalos', 1.6)
            ->assertJsonPath('data.descuento', 0)
            ->assertJsonPath('data.lineas.1.regalo', true)
            ->assertJsonPath('data.lineas.1.importe', 0)
            ->assertJsonPath('data.lineas.1.descuento', 1.6)
            // 34 − 24 de la caja y los 2 regalados costaron 1.
            ->assertJsonPath('data.ganancia', 9);
        $this->assertStock($this->galletas, 46);

        $solo = [[...$this->linea($this->galletas, 'Unidad', 2), 'regalo' => true]];
        $this->vender($solo)->assertJsonValidationErrors('lineas');
        $this->vender([
            [...$this->linea($this->galletas, 'Unidad', 2), 'regalo' => true, 'descuento' => ['tipo' => 'monto', 'valor' => 1]],
            $this->linea($this->galletas, 'Caja x 48', 1),
        ])->assertJsonValidationErrors('lineas.0');
        $this->assertStock($this->galletas, 46);
    }

    public function test_el_descuento_de_una_linea_no_puede_ser_todo_su_valor(): void
    {
        $caja = $this->linea($this->galletas, 'Caja x 48', 1);

        foreach ([
            ['tipo' => 'monto', 'valor' => 34],
            ['tipo' => 'monto', 'valor' => 40],
            ['tipo' => 'porcentaje', 'valor' => 100],
        ] as $descuento) {
            $this->vender([[...$caja, 'descuento' => $descuento]])->assertJsonValidationErrors('lineas.0');
        }
        $this->assertStock($this->galletas, 96);
    }

    public function test_descontar_y_regalar_necesita_su_permiso(): void
    {
        $rol = fn (array $permisos, string $nombre) => $this->postJson('/api/roles', ['nombre' => $nombre, 'permisos' => $permisos])
            ->json('data.id');
        $empleado = fn (int $rol) => User::factory()->create([
            'empresa_id' => $this->dueno->empresa_id, 'rol' => 'vendedor', 'rol_id' => $rol,
        ]);
        $sinPermiso = $empleado($rol(['ventas.crear'], 'Cajero'));
        $conPermiso = $empleado($rol(['ventas.crear', 'ventas.descontar'], 'Encargado'));
        $caja = $this->linea($this->galletas, 'Caja x 48', 1);

        $this->como($sinPermiso);
        $this->vender([$caja])->assertCreated();
        $this->vender([[...$caja, 'descuento' => ['tipo' => 'porcentaje', 'valor' => 5]]])
            ->assertJsonValidationErrors('lineas.0');
        $this->vender([$caja, [...$this->linea($this->galletas, 'Unidad', 1), 'regalo' => true]])
            ->assertJsonValidationErrors('lineas.1');
        $this->vender([$caja], 'efectivo', ['descuento' => ['tipo' => 'monto', 'valor' => 1]])
            ->assertJsonValidationErrors('descuento');

        $this->como($conPermiso);
        $this->vender([$caja], 'efectivo', ['descuento' => ['tipo' => 'monto', 'valor' => 1]])
            ->assertCreated()->assertJsonPath('data.total', 33);
    }

    public function test_corregir_una_venta_conserva_el_descuento_en_proporcion(): void
    {
        // Con 3 cajas más hay para volver a vender todo.
        $this->postJson('/api/compras', ['lineas' => [[...$this->linea($this->galletas, 'Caja x 48', 3), 'costo_unitario' => 24]]])->assertCreated();
        $venta = $this->vender([
            [...$this->linea($this->galletas, 'Caja x 48', 1), 'descuento' => ['tipo' => 'porcentaje', 'valor' => 10]],
            [...$this->linea($this->galletas, 'Unidad', 2), 'regalo' => true],
        ])->assertCreated();
        [$caja, $regalo] = $venta->json('data.lineas.*.id');

        $this->putJson("/api/ventas/{$venta->json('data.id')}", [
            'lineas' => [
                ['linea_id' => $caja, 'cantidad' => 2],
                ['linea_id' => $regalo, 'cantidad' => 3],
                [...$this->linea($this->galletas, 'Unidad', 5), 'descuento' => ['tipo' => 'monto', 'valor' => 1]],
            ],
            'medio_pago_id' => $this->medio('efectivo'), 'recibido' => 100, 'mover_caja' => false,
        ])->assertOk()
            ->assertJsonPath('data.total', 64.2)
            ->assertJsonPath('data.descuento', 7.8)
            ->assertJsonPath('data.regalos', 2.4)
            ->assertJsonPath('data.lineas.0.importe', 61.2)
            ->assertJsonPath('data.lineas.0.descuento', 6.8)
            ->assertJsonPath('data.lineas.1.importe', 0)
            ->assertJsonPath('data.lineas.1.regalo', true)
            ->assertJsonPath('data.lineas.2.importe', 3);
        // 2 cajas + 3 y 5 unidades: salen del stock.
        $this->assertStock($this->galletas, 240 - 96 - 3 - 5);
    }

    public function test_la_nota_de_venta_impresa_muestra_el_descuento_y_el_regalo(): void
    {
        $venta = $this->vender([
            [...$this->linea($this->galletas, 'Caja x 48', 1), 'descuento' => ['tipo' => 'monto', 'valor' => 4]],
            [...$this->linea($this->galletas, 'Unidad', 2), 'regalo' => true],
        ])->assertCreated()->json('data.id');

        foreach (['ticket', 'a4'] as $formato) {
            $this->get("/api/ventas/{$venta}/pdf?formato={$formato}")
                ->assertOk()
                ->assertHeader('Content-Type', 'application/pdf');
        }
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
