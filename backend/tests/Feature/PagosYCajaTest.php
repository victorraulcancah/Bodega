<?php

namespace Tests\Feature;

use App\Events\StockActualizado;
use App\Models\Caja;
use App\Models\Empresa;
use App\Models\User;
use App\Models\Venta;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

class PagosYCajaTest extends TestCase
{
    use RefreshDatabase;

    private User $dueno;

    /** Presentación de un producto a S/ 10 con 100 en stock. */
    private int $unidad;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([StockActualizado::class]);
        $this->dueno = $this->nuevoDueno();
        $this->como($this->dueno);

        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])->json('data.id');
        $this->unidad = $this->postJson('/api/productos', [
            'nombre' => 'Aceite', 'categoria_id' => $categoria, 'unidad_base' => 'unidad',
            'presentaciones' => [
                ['nombre' => 'Unidad', 'factor' => 1, 'se_compra' => true, 'se_vende' => true, 'precio_venta' => 10],
            ],
        ])->assertCreated()->json('data.presentaciones.0.id');
        $this->postJson('/api/compras', ['lineas' => [
            ['presentacion_id' => $this->unidad, 'cantidad' => 100, 'costo_unitario' => 6],
        ]])->assertCreated();
    }

    public function test_cada_bodega_empieza_con_cuatro_medios_y_crea_los_suyos(): void
    {
        $this->getJson('/api/medios-pago')
            ->assertOk()
            ->assertJsonCount(4, 'data')
            ->assertJsonPath('data.0.nombre', 'Efectivo')
            ->assertJsonPath('data.3.tipo', 'credito');

        $tarjeta = $this->postJson('/api/medios-pago', ['nombre' => 'Tarjeta', 'tipo' => 'digital', 'detalle' => 'POS'])
            ->assertCreated()->json('data.id');
        $this->postJson('/api/medios-pago', ['nombre' => 'tarjeta', 'tipo' => 'digital'])
            ->assertJsonValidationErrors(['nombre']);
        $this->postJson('/api/medios-pago', ['nombre' => 'Raro', 'tipo' => 'bitcoin'])
            ->assertJsonValidationErrors(['tipo']);

        $this->vender($tarjeta)
            ->assertCreated()
            ->assertJsonPath('data.medio_pago.nombre', 'Tarjeta')
            ->assertJsonPath('data.recibido', null);

        // Cambiar el nombre no cambia lo ya cobrado.
        $this->putJson("/api/medios-pago/{$tarjeta}", ['nombre' => 'Visa', 'tipo' => 'efectivo'])
            ->assertOk()
            ->assertJsonPath('data.tipo', 'digital');
        $this->getJson('/api/ventas')->assertJsonPath('data.0.medio_pago.nombre', 'Tarjeta');

        $this->putJson("/api/medios-pago/{$tarjeta}", ['activo' => false])->assertOk();
        $this->getJson('/api/medios-pago')->assertJsonCount(4, 'data');
        $this->getJson('/api/medios-pago?todos=1')->assertJsonCount(5, 'data');
        $this->vender($tarjeta)->assertJsonValidationErrors(['medio_pago_id']);
    }

    public function test_no_se_apaga_el_ultimo_efectivo_y_el_tipo_manda_al_cobrar(): void
    {
        $efectivo = $this->medio('Efectivo');
        $this->putJson("/api/medios-pago/{$efectivo}", ['activo' => false])->assertJsonValidationErrors(['activo']);

        $this->vender($efectivo, ['recibido' => 5])->assertJsonValidationErrors(['recibido']);
        // Un fiado propio también pide a quién.
        $vale = $this->postJson('/api/medios-pago', ['nombre' => 'Vale de la casa', 'tipo' => 'credito'])->json('data.id');
        $this->vender($vale)->assertJsonValidationErrors(['cliente']);
        $this->vender($vale, ['cliente' => 'Rosa'])->assertCreated()->assertJsonPath('data.cliente', 'Rosa');
    }

    public function test_el_turno_de_caja_cuenta_solo_el_efectivo(): void
    {
        $this->getJson('/api/caja')->assertOk()->assertJsonPath('data', null);
        // Con la caja cerrada se vende igual, pero no entra en ningún turno.
        $this->vender($this->medio('Efectivo'), ['recibido' => 10])->assertCreated();

        $caja = $this->postJson('/api/caja/abrir', ['monto_apertura' => 50])
            ->assertCreated()
            ->assertJsonPath('data.esperado', 50)
            ->json('data.id');
        $this->postJson('/api/caja/abrir', ['monto_apertura' => 1])->assertJsonValidationErrors(['caja']);

        $this->vender($this->medio('Efectivo'), ['recibido' => 20])->assertCreated();
        $this->vender($this->medio('Yape'))->assertCreated();
        $this->vender($this->medio('Fiado'), ['cliente' => 'Juan'])->assertCreated();

        $this->mover($caja, 'ingreso', 15, 'Sencillo')->assertOk();
        $this->mover($caja, 'egreso', 30, 'Pago de luz')->assertOk()->assertJsonPath('data.esperado', 45);
        $this->mover($caja, 'egreso', 45.5, 'Demasiado')->assertJsonValidationErrors(['monto']);

        $this->getJson('/api/caja')
            ->assertJsonPath('data.monto_apertura', 50)
            ->assertJsonPath('data.ingresos', 15)
            ->assertJsonPath('data.egresos', 30)
            ->assertJsonPath('data.esperado', 45)
            ->assertJsonCount(3, 'data.cobros')
            ->assertJsonCount(2, 'data.movimientos')
            ->assertJsonPath('data.movimientos.0.motivo', 'Pago de luz');

        $this->postJson('/api/caja/cerrar', ['caja_id' => $caja, 'monto_contado' => 43.5, 'observacion' => 'Vuelto mal dado'])
            ->assertOk()
            ->assertJsonPath('data.abierta', false)
            ->assertJsonPath('data.esperado', 45)
            ->assertJsonPath('data.diferencia', -1.5);

        $this->postJson('/api/caja/cerrar', ['caja_id' => $caja, 'monto_contado' => 0])->assertJsonValidationErrors(['caja']);
        $this->mover($caja, 'ingreso', 1, 'Tarde')->assertJsonValidationErrors(['caja']);

        $this->getJson('/api/cajas')->assertJsonCount(1, 'data')->assertJsonPath('data.0.diferencia', -1.5);
        $this->getJson("/api/cajas/{$caja}")->assertJsonPath('data.observacion', 'Vuelto mal dado');

        // Lo vendido después ya no cambia el turno cerrado; se puede abrir otro.
        $this->vender($this->medio('Efectivo'), ['recibido' => 10])->assertCreated();
        $this->assertSame(3, Venta::where('caja_id', $caja)->count());
        $this->postJson('/api/caja/abrir', ['monto_apertura' => 43.5])->assertCreated();
        $this->assertSame(2, Caja::count());
    }

    public function test_un_reintento_no_anota_dos_veces(): void
    {
        $caja = $this->postJson('/api/caja/abrir', ['monto_apertura' => 0])->json('data.id');

        $this->mover($caja, 'ingreso', 10, 'Cambio', 'cel-9')->assertOk();
        $this->mover($caja, 'ingreso', 10, 'Cambio', 'cel-9')->assertOk()->assertJsonPath('data.esperado', 10);
    }

    public function test_los_permisos_reparten_caja_y_medios_de_pago(): void
    {
        $caja = $this->postJson('/api/caja/abrir', ['monto_apertura' => 20])->json('data.id');

        $sinCaja = $this->empleado(['ventas.crear']);
        $this->como($sinCaja)->getJson('/api/caja')->assertForbidden();
        $this->como($sinCaja)->getJson('/api/medios-pago?todos=1')->assertOk();
        $this->como($sinCaja)->postJson('/api/medios-pago', ['nombre' => 'X', 'tipo' => 'digital'])->assertForbidden();

        $cajero = $this->empleado(['caja.movimientos'], 'Apoyo');
        $this->como($cajero)->getJson('/api/caja')->assertOk();
        $this->como($cajero)->postJson('/api/caja/movimientos', [
            'caja_id' => $caja, 'tipo' => 'ingreso', 'monto' => 1, 'motivo' => 'Sencillo',
        ])->assertOk();
        $this->como($cajero)->postJson('/api/caja/cerrar', ['caja_id' => $caja, 'monto_contado' => 21])->assertForbidden();

        $encargado = $this->empleado(['caja.abrir', 'metodos-de-pago.crear'], 'Encargado');
        $this->como($encargado)->postJson('/api/medios-pago', ['nombre' => 'BCP', 'tipo' => 'digital'])->assertCreated();
        $this->como($encargado)->postJson('/api/caja/cerrar', ['caja_id' => $caja, 'monto_contado' => 21])
            ->assertOk()->assertJsonPath('data.diferencia', 0);
    }

    public function test_cada_bodega_tiene_su_caja_y_sus_medios(): void
    {
        $caja = $this->postJson('/api/caja/abrir', ['monto_apertura' => 20])->json('data.id');
        $medio = $this->medio('Yape');

        $this->como($this->nuevoDueno());

        $this->getJson('/api/caja')->assertJsonPath('data', null);
        $this->getJson("/api/cajas/{$caja}")->assertNotFound();
        $this->putJson("/api/medios-pago/{$medio}", ['activo' => false])->assertNotFound();
        $this->mover($caja, 'ingreso', 1, 'Ajeno')->assertJsonValidationErrors(['caja']);
        // Cada una puede tener su propia caja abierta.
        $this->postJson('/api/caja/abrir', ['monto_apertura' => 5])->assertCreated();
    }

    private function nuevoDueno(): User
    {
        $empresa = Empresa::factory()->conAlquiler()->create();

        return User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);
    }

    private function como(User $usuario): static
    {
        return $this->olvidarSesion()->actingAs($usuario->fresh(), 'api');
    }

    private function empleado(array $permisos, string $rol = 'Empleado'): User
    {
        $id = $this->como($this->dueno)
            ->postJson('/api/roles', ['nombre' => $rol, 'permisos' => $permisos])
            ->assertCreated()->json('data.id');

        return User::factory()->create(['empresa_id' => $this->dueno->empresa_id, 'rol' => 'vendedor', 'rol_id' => $id]);
    }

    private function medio(string $nombre): int
    {
        return collect($this->getJson('/api/medios-pago')->json('data'))->firstWhere('nombre', $nombre)['id'];
    }

    private function vender(int $medio, array $pago = []): TestResponse
    {
        return $this->postJson('/api/ventas', [
            'medio_pago_id' => $medio, ...$pago,
            'lineas' => [['presentacion_id' => $this->unidad, 'cantidad' => 1]],
        ]);
    }

    private function mover(int $caja, string $tipo, float $monto, string $motivo, ?string $referencia = null): TestResponse
    {
        return $this->postJson('/api/caja/movimientos', [
            'caja_id' => $caja, 'tipo' => $tipo, 'monto' => $monto, 'motivo' => $motivo,
            'referencia_externa' => $referencia,
        ]);
    }
}
