<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

class AsistenteTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    private int $presentacion;

    private int $categoria;

    private int $proveedor;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->travelTo('2026-12-10 10:00:00');
        $this->dueno = $this->entrar();

        $this->categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->json('data.id');
        $this->presentacion = $this->producto('Azúcar rubia', 4.5);
        $this->proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora Norte'])->json('data.id');
        $this->postJson('/api/compras', [
            'proveedor_id' => $this->proveedor,
            'lineas' => [['presentacion_id' => $this->presentacion, 'cantidad' => 100, 'costo_unitario' => 3]],
        ])->assertCreated();

        $rosa = $this->postJson('/api/clientes', ['nombre' => 'Rosa Quispe'])->json('data.id');
        $fiado = collect($this->getJson('/api/medios-pago')->json('data'))
            ->first(fn (array $m) => strcasecmp($m['nombre'], 'fiado') === 0)['id'];
        $this->postJson('/api/ventas', [
            'medio_pago_id' => $fiado,
            'cliente_id' => $rosa,
            'lineas' => [['presentacion_id' => $this->presentacion, 'cantidad' => 10]],
        ])->assertCreated();
    }

    public function test_saluda_con_sugerencias_de_la_pantalla(): void
    {
        $this->preguntar('')
            ->assertJsonPath('data.sugerencias.0', 'Ventas de hoy')
            ->assertJsonFragment(['¿Qué puedes hacer?']);

        $this->preguntar('', pantalla: 'caja')
            ->assertJsonPath('data.sugerencias.0', '¿Cuánto hay en caja?');
    }

    public function test_cuanto_se_vendio(): void
    {
        $this->assertStringContainsString('Vendiste **S/ 45.00** hoy, en 1 venta', $this->texto('Ventas de hoy'));
        $this->assertStringContainsString('No hay ventas ayer', $this->texto('¿cuánto vendí ayer?'));
        $this->assertStringContainsString('este mes', $this->texto('ventas de este mes'));
    }

    public function test_ganancia_y_mas_vendido(): void
    {
        $this->assertStringContainsString('Ganaste **S/ 15.00** hoy', $this->texto('¿Cuánto gané hoy?'));
        $this->assertStringContainsString('1. Azúcar rubia', $this->texto('Lo más vendido'));
    }

    public function test_quien_me_debe_y_cuanto_me_debe_alguien(): void
    {
        $this->assertStringContainsString('Rosa Quispe: S/ 45.00', $this->texto('¿Quién me debe?'));
        $this->assertStringContainsString('Te deben **S/ 45.00**', $this->texto('cuanto me debe rosa'));
        $this->assertStringContainsString('No encontré', $this->texto('cuanto me debe pedro'));
    }

    public function test_a_quien_le_debo_y_lo_vencido(): void
    {
        $this->assertStringContainsString('No le debes nada', $this->texto('¿A quién le debo?'));

        $this->postJson('/api/cuentas-por-pagar/deudas', [
            'proveedor_id' => $this->proveedor, 'concepto' => 'Gaseosas', 'monto' => 80, 'vence' => '2026-12-12',
        ])->assertSuccessful();
        $this->assertStringContainsString('Distribuidora Norte: S/ 80.00', $this->texto('a quien le debo'));
        $this->assertStringContainsString('ninguna deuda vencida', $this->texto('Deudas vencidas'));

        $this->travelTo('2026-12-15 10:00:00');
        $this->entrar($this->dueno);
        $this->assertStringContainsString('venció el 12/12', $this->texto('Deudas vencidas'));
    }

    public function test_la_caja(): void
    {
        $this->assertStringContainsString('**cerrada**', $this->texto('¿Cuánto hay en caja?'));

        $this->postJson('/api/caja/abrir', ['monto_apertura' => 50])->assertSuccessful();
        $this->assertStringContainsString('**S/ 50.00** en efectivo', $this->texto('cuanto hay en caja'));
    }

    public function test_precio_y_stock_de_un_producto(): void
    {
        $texto = $this->texto('precio del azucar');
        $this->assertStringContainsString('**Azúcar rubia**', $texto);
        $this->assertStringContainsString('Hay: 90 kg', $texto);
        $this->assertStringContainsString('S/ 4.50', $texto);

        // Solo el nombre también vale.
        $this->assertStringContainsString('**Azúcar rubia**', $this->texto('azucar'));
    }

    public function test_pregunta_el_nombre_cuando_le_falta(): void
    {
        $pide = $this->texto('Precio de un producto');
        $this->assertSame('¿Qué producto busco? Escribe su nombre.', $pide);
        $this->assertStringContainsString('**Azúcar rubia**', $this->texto('rubia', anterior: $pide));
    }

    public function test_que_compro_un_cliente(): void
    {
        $pide = $this->texto('¿Qué compró un cliente?');
        $this->assertSame('¿De qué cliente? Escribe su nombre.', $pide);
        $this->assertStringContainsString('Lo último que compró **Rosa Quispe**', $this->texto('rosa', anterior: $pide));
        $this->assertStringContainsString('no compró nada ayer', $this->texto('que compro rosa ayer'));
    }

    public function test_productos_sin_stock(): void
    {
        $this->producto('Fideos', 3);

        $texto = $this->texto('Productos sin stock');
        $this->assertStringContainsString('**1** producto sin stock', $texto);
        $this->assertStringContainsString('- Fideos', $texto);
    }

    public function test_compras_de_hoy_y_por_recibir(): void
    {
        $this->assertStringContainsString('Distribuidora Norte: S/ 300.00', $this->texto('Compras de hoy'));
        $this->assertStringContainsString('No tienes compras pendientes', $this->texto('Compras por recibir'));

        $this->postJson('/api/compras', [
            'proveedor_id' => $this->proveedor,
            'por_recibir' => true,
            'recibida' => false,
            'lineas' => [['presentacion_id' => $this->presentacion, 'cantidad' => 5, 'costo_unitario' => 3]],
        ])->assertCreated();
        $this->assertStringContainsString('**1** compra por recibir', $this->texto('Compras por recibir'));
    }

    public function test_alertas(): void
    {
        $texto = $this->texto('Alertas del negocio');
        $this->assertStringContainsString('La caja está cerrada', $texto);
        $this->assertStringContainsString('Te deben **S/ 45.00**', $texto);
    }

    public function test_sunat_al_dia(): void
    {
        $this->assertStringContainsString('Todo al día con SUNAT', $this->texto('Boletas pendientes con SUNAT'));
    }

    public function test_explica_como_se_hace(): void
    {
        $this->preguntar('¿Cómo abro la caja?')
            ->assertJsonPath('data.ir', 'caja')
            ->assertSee('Abrir la caja');

        $this->assertStringContainsString('**Vender fiado**', $this->texto('como vendo fiado'));
        $this->assertStringContainsString('**Comprar al crédito**', $this->texto('como compro al credito'));
        $this->assertStringContainsString('**Si el proveedor no trae todo**', $this->texto('que hago si el proveedor no trajo todo, como hago'));
        $this->assertStringContainsString('**Cobrarle a un cliente**', $this->texto('como registro un cobro'));

        $this->preguntar('como creo un producto')->assertJsonPath('data.muestrame', 'Crear un producto');
    }

    public function test_cada_guia_sale_con_su_titulo(): void
    {
        $titulos = $this->preguntar('¿Cómo se hace?')->json('data.sugerencias');
        $this->assertGreaterThan(10, count($titulos));

        foreach ($titulos as $titulo) {
            $this->assertStringStartsWith("**{$titulo}**", $this->texto($titulo));
        }
    }

    public function test_que_puedes_hacer_y_lo_que_no_entiende(): void
    {
        $this->assertStringContainsString('Esto me puedes preguntar', $this->texto('¿Qué puedes hacer?'));
        $this->preguntar('xyzw qwerty asdf zxcv')->assertSee('No te entend');
    }

    public function test_solo_contesta_lo_que_el_rol_deja_ver(): void
    {
        $vendedor = User::factory()->create(['empresa_id' => $this->dueno->empresa_id, 'rol' => 'vendedor']);
        $this->entrar($vendedor);

        $sugerencias = $this->preguntar('')->json('data.sugerencias');
        $this->assertContains('Ventas de hoy', $sugerencias);
        $this->assertNotContains('¿Cuánto hay en caja?', $sugerencias);
        $this->assertNotContains('¿Quién me debe?', $sugerencias);

        $sinPermiso = 'Tu usuario no tiene permiso para ver eso. Pídeselo al dueño de la bodega.';
        foreach (['quien me debe', 'a quien le debo', 'cuanto hay en caja', 'cuanto gane hoy', 'compras de hoy'] as $pregunta) {
            $this->assertSame($sinPermiso, $this->texto($pregunta), $pregunta);
        }
        $this->assertStringNotContainsString('Ganancia', $this->texto('ventas de hoy'));
    }

    public function test_no_ve_lo_de_otra_bodega(): void
    {
        $this->entrar();

        $this->assertStringContainsString('No hay ventas hoy', $this->texto('Ventas de hoy'));
        $this->assertStringContainsString('Nadie te debe nada', $this->texto('¿Quién me debe?'));
        $this->assertStringContainsString('No encontré', $this->texto('precio del azucar'));
    }

    private function preguntar(string $pregunta, string $anterior = '', string $pantalla = ''): TestResponse
    {
        return $this->getJson('/api/asistente?'.http_build_query(compact('pregunta', 'anterior', 'pantalla')))
            ->assertOk();
    }

    private function texto(string $pregunta, string $anterior = ''): string
    {
        return $this->preguntar($pregunta, $anterior)->json('data.texto');
    }

    private function entrar(?User $usuario = null): User
    {
        $usuario ??= User::factory()->create([
            'empresa_id' => Empresa::factory()->conAlquiler(-10, 90)->create()->id,
            'rol' => 'dueno',
        ]);
        $this->olvidarSesion()->actingAs($usuario->fresh(), 'api');

        return $usuario;
    }

    private function producto(string $nombre, float $precio): int
    {
        return $this->postJson('/api/productos', [
            'nombre' => $nombre, 'categoria_id' => $this->categoria, 'unidad_base' => 'kilogramo',
            'presentaciones' => [
                ['nombre' => 'Kilo', 'factor' => 1, 'precio_venta' => $precio, 'se_vende' => true, 'se_compra' => true],
            ],
        ])->assertCreated()->json('data.presentaciones.0.id');
    }
}
