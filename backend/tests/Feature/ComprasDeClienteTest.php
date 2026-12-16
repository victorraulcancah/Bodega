<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Empresa;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Tests\TestCase;

/** "¿Qué compró este cliente tal día?" */
class ComprasDeClienteTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    private int $presentacion;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->travelTo('2026-12-10 10:00:00');
        $this->dueno = $this->entrar();

        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->json('data.id');
        $producto = $this->postJson('/api/productos', [
            'nombre' => 'Aceite', 'categoria_id' => $categoria, 'unidad_base' => 'unidad',
            'presentaciones' => [
                ['nombre' => 'Unidad', 'factor' => 1, 'precio_venta' => 10, 'se_vende' => true, 'se_compra' => true],
            ],
        ])->assertCreated()->json('data');
        $this->presentacion = $producto['presentaciones'][0]['id'];

        $proveedor = $this->postJson('/api/proveedores', ['nombre' => 'Distribuidora'])->json('data.id');
        $this->postJson('/api/compras', [
            'proveedor_id' => $proveedor,
            'lineas' => [['presentacion_id' => $this->presentacion, 'cantidad' => 100, 'costo_unitario' => 6]],
        ])->assertCreated();
    }

    public function test_salen_solo_las_ventas_de_ese_cliente_en_ese_dia(): void
    {
        $rosa = $this->cliente('Rosa');
        $juan = $this->cliente('Juan');
        $this->fiar($rosa, 2);
        $this->fiar($rosa, 3);
        $this->fiar($juan, 7);
        $this->travelTo('2026-12-11 10:00:00');
        $this->entrar($this->dueno);
        $this->fiar($rosa, 5);

        $this->getJson("/api/ventas/de-cliente/{$rosa}?fecha=2026-12-10")
            ->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('resumen.cantidad', 2)
            ->assertJsonPath('resumen.total', 50)
            ->assertJsonPath('data.0.lineas.0.producto', 'Aceite');

        $this->getJson("/api/ventas/de-cliente/{$rosa}?fecha=2026-12-09")
            ->assertOk()->assertJsonCount(0, 'data')->assertJsonPath('resumen.total', 0);
    }

    public function test_hay_que_decir_el_dia(): void
    {
        $this->getJson('/api/ventas/de-cliente/'.$this->cliente('Rosa'))
            ->assertStatus(422)->assertJsonValidationErrors('fecha');
    }

    public function test_no_se_puede_preguntar_por_el_cliente_de_otra_bodega(): void
    {
        $rosa = $this->cliente('Rosa');
        $this->entrar();

        $this->getJson("/api/ventas/de-cliente/{$rosa}?fecha=2026-12-10")->assertNotFound();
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

    private function cliente(string $nombre): int
    {
        return $this->postJson('/api/clientes', ['nombre' => $nombre])->assertCreated()->json('data.id');
    }

    private function fiar(int $cliente, int $unidades): void
    {
        $fiado = collect($this->getJson('/api/medios-pago')->json('data'))
            ->first(fn (array $m) => strcasecmp($m['nombre'], 'fiado') === 0)['id'];

        $this->postJson('/api/ventas', [
            'medio_pago_id' => $fiado,
            'cliente_id' => $cliente,
            'lineas' => [['presentacion_id' => $this->presentacion, 'cantidad' => $unidades]],
        ])->assertCreated();
    }
}
