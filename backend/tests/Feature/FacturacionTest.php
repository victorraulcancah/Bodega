<?php

namespace Tests\Feature;

use App\Enums\EstadoSunat;
use App\Events\ComprobanteActualizado;
use App\Models\Comprobante;
use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use App\Models\User;
use App\Models\Venta;
use App\Services\Facturacion\GreenterSunatGateway;
use App\Services\Facturacion\RespuestaSunat;
use App\Services\Interfaces\SunatGatewayInterface;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Tests\TestCase;

/** Firma de verdad; lo único simulado es la entrega a SUNAT. */
class SunatSimulado extends GreenterSunatGateway
{
    public EstadoSunat $estado = EstadoSunat::Aceptado;

    /** @var array<int, string> */
    public array $enviados = [];

    public function enviar(string $nombreArchivo, string $xml, Empresa $empresa, ConfiguracionSunat $config): RespuestaSunat
    {
        $this->enviados[] = $nombreArchivo;

        return new RespuestaSunat(
            $this->estado,
            $this->estado === EstadoSunat::Aceptado ? '0' : '2000',
            "Respuesta simulada: {$this->estado->value}",
            [],
            $this->estado === EstadoSunat::Error ? null : base64_encode('zip-simulado'),
        );
    }
}

class FacturacionTest extends TestCase
{
    use RefreshDatabase;

    private SunatSimulado $sunat;

    private User $dueno;

    protected function setUp(): void
    {
        parent::setUp();

        Event::fake([ComprobanteActualizado::class]);
        $this->sunat = new SunatSimulado;
        $this->app->instance(SunatGatewayInterface::class, $this->sunat);
        $this->dueno = $this->crearDueno('20000000001');
        $this->como($this->dueno);
    }

    private function crearDueno(string $ruc): User
    {
        $empresa = Empresa::factory()->conAlquiler()->create(['ruc' => $ruc]);

        return User::factory()->create(['empresa_id' => $empresa->id, 'rol' => 'dueno']);
    }

    private function como(User $usuario): static
    {
        return $this->olvidarSesion()->actingAs($usuario->fresh(), 'api');
    }

    /** @return array<string, mixed> */
    private function datosSunat(array $cambios = []): array
    {
        return [
            'razon_social' => 'EMPRESA DE PRUEBA SAC', 'direccion' => 'Av. Siempre Viva 123', 'ubigeo' => '150101',
            'departamento' => 'Lima', 'provincia' => 'Lima', 'distrito' => 'Lima',
            'usuario_sol' => 'MODDATOS', 'clave_sol' => 'moddatos', 'entorno' => 'beta',
            'certificado' => UploadedFile::fake()->createWithContent(
                'certificado.pem',
                file_get_contents(base_path('tests/fixtures/certificado-de-prueba.pem')),
            ),
            ...$cambios,
        ];
    }

    private function configurar(): void
    {
        $this->post('/api/facturacion/configuracion', $this->datosSunat(), ['Accept' => 'application/json'])->assertOk();
    }

    /** @return array<string, mixed> */
    private function boleta(array $cambios = []): array
    {
        return [
            'tipo' => 'boleta',
            'detalles' => [['descripcion' => 'Arroz 5 kg', 'cantidad' => 2, 'precio' => 50]],
            ...$cambios,
        ];
    }

    private function factura(array $cambios = []): array
    {
        return $this->boleta([
            'tipo' => 'factura',
            'cliente' => ['num_doc' => '20123456789', 'nombre' => 'CLIENTE SAC'],
            ...$cambios,
        ]);
    }

    public function test_el_dueno_sube_su_certificado_y_los_secretos_quedan_cifrados(): void
    {
        $this->post('/api/facturacion/configuracion', $this->datosSunat(), ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJsonPath('data.certificado.titular', 'EMPRESA DE PRUEBA SAC')
            ->assertJsonPath('advertencias', [])
            ->assertJsonMissingPath('data.clave_sol')
            ->assertDontSee('PRIVATE KEY');

        $fila = DB::table('configuraciones_sunat')->first();
        $this->assertStringNotContainsString('PRIVATE KEY', $fila->certificado);
        $this->assertStringNotContainsString('moddatos', $fila->clave_sol);

        $this->getJson('/api/facturacion/series')->assertOk()->assertJsonCount(6, 'data');

        // Después se puede cambiar un dato sin volver a subir nada.
        $sinSecretos = collect($this->datosSunat(['razon_social' => 'NUEVO NOMBRE SAC']))
            ->except(['certificado', 'usuario_sol', 'clave_sol'])->all();
        $this->postJson('/api/facturacion/configuracion', $sinSecretos)
            ->assertOk()
            ->assertJsonPath('data.usuario_sol', 'MODDATOS');
    }

    public function test_rechaza_un_archivo_que_no_es_certificado(): void
    {
        $datos = $this->datosSunat(['certificado' => UploadedFile::fake()->createWithContent('x.pem', 'hola')]);

        $this->post('/api/facturacion/configuracion', $datos, ['Accept' => 'application/json'])
            ->assertStatus(422)
            ->assertJsonValidationErrors('certificado');
    }

    public function test_un_vendedor_emite_pero_no_toca_la_configuracion(): void
    {
        $this->configurar();
        $vendedor = User::factory()->create(['empresa_id' => $this->dueno->empresa_id, 'rol' => 'vendedor']);
        $this->como($vendedor);

        $this->getJson('/api/facturacion/configuracion')->assertForbidden();
        $this->postJson('/api/comprobantes', $this->boleta())->assertCreated();
    }

    public function test_sin_configurar_no_se_puede_emitir(): void
    {
        $this->postJson('/api/comprobantes', $this->boleta())
            ->assertStatus(422)
            ->assertJsonValidationErrors('configuracion');
    }

    public function test_emite_una_boleta_numerada_firmada_y_aceptada(): void
    {
        $this->configurar();

        $id = $this->postJson('/api/comprobantes', $this->boleta())
            ->assertCreated()
            ->assertJsonPath('data.numero_completo', 'B001-1')
            ->assertJsonPath('data.cliente.nombre', 'CLIENTES VARIOS')
            ->assertJsonPath('data.totales.total', 100)
            ->assertJsonPath('data.totales.gravadas', 84.75)
            ->assertJsonPath('data.totales.igv', 15.25)
            ->assertJsonPath('data.sunat.estado', 'aceptado')
            ->json('data.id');

        $comprobante = Comprobante::findOrFail($id);
        $this->assertStringContainsString('<ds:SignatureValue>', $comprobante->xml);
        $this->assertStringContainsString('B001-1', $comprobante->xml);
        $this->assertNotEmpty($comprobante->hash);
        $this->assertSame(['20000000001-03-B001-1'], $this->sunat->enviados);
        Event::assertDispatched(ComprobanteActualizado::class);

        $this->postJson('/api/comprobantes', $this->boleta())->assertJsonPath('data.numero_completo', 'B001-2');
    }

    public function test_reintentar_con_la_misma_referencia_no_duplica(): void
    {
        $this->configurar();
        $datos = $this->boleta(['referencia_externa' => 'venta-001']);

        $primero = $this->postJson('/api/comprobantes', $datos)->assertCreated()->json('data.id');
        $this->postJson('/api/comprobantes', $datos)->assertOk()->assertJsonPath('data.id', $primero);

        $this->assertDatabaseCount('comprobantes', 1);
        $this->assertCount(1, $this->sunat->enviados);
    }

    public function test_reglas_del_cliente(): void
    {
        $this->configurar();

        $this->postJson('/api/comprobantes', $this->boleta(['tipo' => 'factura']))
            ->assertStatus(422)->assertJsonValidationErrors('cliente.num_doc');

        $grande = ['detalles' => [['descripcion' => 'Compra grande', 'cantidad' => 1, 'precio' => 700]]];
        $this->postJson('/api/comprobantes', $this->boleta($grande))
            ->assertStatus(422)->assertJsonValidationErrors('cliente.num_doc');

        $this->postJson('/api/comprobantes', $this->boleta([...$grande, 'cliente' => ['num_doc' => '45678912', 'nombre' => 'Ana']]))
            ->assertCreated();

        // Un rechazo por datos no gasta numeración.
        $this->assertDatabaseHas('series', ['serie' => 'F001', 'ultimo_numero' => 0]);
    }

    public function test_calcula_exoneradas_y_gratuitas(): void
    {
        $this->configurar();

        $this->postJson('/api/comprobantes', $this->factura(['detalles' => [
            ['descripcion' => 'Gravado', 'cantidad' => 3, 'precio' => 3.5],
            ['descripcion' => 'Exonerado', 'cantidad' => 1, 'precio' => 10, 'tipo_igv' => 'exonerado'],
            ['descripcion' => 'Regalo', 'cantidad' => 1, 'afectacion' => '15', 'valor_gratuito' => 5],
        ]]))
            ->assertCreated()
            ->assertJsonPath('data.totales.total', 20.5)
            ->assertJsonPath('data.totales.gravadas', 8.9)
            ->assertJsonPath('data.totales.igv', 1.6)
            ->assertJsonPath('data.totales.exoneradas', 10)
            ->assertJsonPath('data.totales.gratuitas', 5);
    }

    public function test_venta_al_credito_exige_cuotas_que_sumen_el_total(): void
    {
        $this->configurar();
        $fecha = today()->addDays(15)->toDateString();

        $this->postJson('/api/comprobantes', $this->factura(['forma_pago' => 'credito', 'cuotas' => [['fecha' => $fecha, 'monto' => 90]]]))
            ->assertStatus(422)->assertJsonValidationErrors('cuotas');

        $this->postJson('/api/comprobantes', $this->factura(['forma_pago' => 'credito', 'cuotas' => [['fecha' => $fecha, 'monto' => 100]]]))
            ->assertCreated()->assertJsonPath('data.forma_pago', 'credito');
    }

    public function test_nota_de_credito_anula_y_no_supera_el_saldo(): void
    {
        $this->configurar();
        $boleta = $this->postJson('/api/comprobantes', $this->boleta())->json('data.id');

        $this->postJson('/api/notas', ['tipo' => 'nota_credito', 'comprobante_id' => $boleta, 'motivo_codigo' => '01'])
            ->assertCreated()
            ->assertJsonPath('data.numero_completo', 'BC01-1')
            ->assertJsonPath('data.afectado.numero_completo', 'B001-1')
            ->assertJsonPath('data.totales.total', 100)
            ->assertJsonPath('data.sunat.estado', 'aceptado');

        $this->postJson('/api/notas', ['tipo' => 'nota_credito', 'comprobante_id' => $boleta, 'motivo_codigo' => '01'])
            ->assertStatus(422)->assertJsonValidationErrors('detalles');
    }

    public function test_nota_de_debito_sobre_factura(): void
    {
        $this->configurar();
        $factura = $this->postJson('/api/comprobantes', $this->factura())->json('data.id');

        $this->postJson('/api/notas', ['tipo' => 'nota_debito', 'comprobante_id' => $factura, 'motivo_codigo' => '01'])
            ->assertStatus(422)->assertJsonValidationErrors('detalles');

        $this->postJson('/api/notas', [
            'tipo' => 'nota_debito', 'comprobante_id' => $factura, 'motivo_codigo' => '01',
            'detalles' => [['descripcion' => 'Interés por mora', 'cantidad' => 1, 'precio' => 5]],
        ])
            ->assertCreated()
            ->assertJsonPath('data.numero_completo', 'FD01-1')
            ->assertJsonPath('data.totales.total', 5);
    }

    public function test_no_hay_notas_sobre_comprobantes_rechazados(): void
    {
        $this->configurar();
        $this->sunat->estado = EstadoSunat::Rechazado;
        $boleta = $this->postJson('/api/comprobantes', $this->boleta())
            ->assertJsonPath('data.sunat.estado', 'rechazado')->json('data.id');

        $this->postJson('/api/notas', ['tipo' => 'nota_credito', 'comprobante_id' => $boleta, 'motivo_codigo' => '01'])
            ->assertStatus(422)->assertJsonValidationErrors('comprobante_id');
    }

    public function test_si_sunat_falla_se_puede_reenviar_una_vez_aceptado_ya_no(): void
    {
        $this->configurar();
        $this->sunat->estado = EstadoSunat::Error;
        $id = $this->postJson('/api/comprobantes', $this->boleta())
            ->assertCreated()->assertJsonPath('data.sunat.estado', 'error')->json('data.id');

        $this->getJson("/api/comprobantes/{$id}/cdr")->assertNotFound();

        $this->sunat->estado = EstadoSunat::Aceptado;
        $this->postJson("/api/comprobantes/{$id}/enviar")->assertOk()->assertJsonPath('data.sunat.estado', 'aceptado');
        $this->postJson("/api/comprobantes/{$id}/enviar")->assertStatus(422);
    }

    public function test_descarga_ticket_a4_xml_y_cdr(): void
    {
        $this->configurar();
        $id = $this->postJson('/api/comprobantes', $this->factura())->json('data.id');

        foreach (['ticket', 'a4'] as $formato) {
            $pdf = $this->get("/api/comprobantes/{$id}/pdf?formato={$formato}")
                ->assertOk()->assertHeader('Content-Type', 'application/pdf')->getContent();

            $this->assertStringStartsWith('%PDF', $pdf);
            $this->assertSame(1, preg_match_all('/\/Type\s*\/Page[^s]/', $pdf), "El {$formato} debe ocupar una página.");
        }

        $this->get("/api/comprobantes/{$id}/xml")->assertOk()->assertSee('<ds:Signature', false);
        $this->get("/api/comprobantes/{$id}/cdr")->assertOk()->assertHeader('Content-Type', 'application/zip');
        $this->getJson('/api/comprobantes?buscar=F001&tipo=factura')->assertOk()->assertJsonCount(1, 'data');
    }

    public function test_otra_empresa_no_ve_ni_usa_comprobantes_ajenos(): void
    {
        $this->configurar();
        $ajeno = $this->postJson('/api/comprobantes', $this->boleta())->json('data.id');

        $this->como($this->crearDueno('20999999999'));
        $this->configurar();

        $this->getJson('/api/comprobantes')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson("/api/comprobantes/{$ajeno}")->assertNotFound();
        $this->get("/api/comprobantes/{$ajeno}/pdf")->assertNotFound();
        $this->postJson('/api/notas', ['tipo' => 'nota_credito', 'comprobante_id' => $ajeno, 'motivo_codigo' => '01'])
            ->assertStatus(422)->assertJsonValidationErrors('comprobante_id');
        // Su numeración es independiente.
        $this->postJson('/api/comprobantes', $this->boleta())->assertJsonPath('data.numero_completo', 'B001-1');
    }

    public function test_la_serie_continua_donde_se_indique_y_no_retrocede(): void
    {
        $this->configurar();

        $this->postJson('/api/facturacion/series', ['tipo' => 'boleta', 'serie' => 'b001', 'ultimo_numero' => 150])->assertOk();
        $this->postJson('/api/comprobantes', $this->boleta())->assertJsonPath('data.numero_completo', 'B001-151');

        $this->postJson('/api/facturacion/series', ['tipo' => 'boleta', 'serie' => 'B001', 'ultimo_numero' => 10])
            ->assertStatus(422)->assertJsonValidationErrors('ultimo_numero');
    }

    public function test_cobrar_con_boleta_emite_y_queda_unida_a_la_venta(): void
    {
        $this->configurar();
        [$arroz, $caja] = $this->catalogo();

        $venta = $this->cobro([
            ['presentacion_id' => $caja, 'cantidad' => 1],
            ['producto_id' => $arroz, 'suelto' => ['modo' => 'medida', 'valor' => 0.25]],
            ['producto_id' => $arroz, 'suelto' => ['modo' => 'monto', 'valor' => 2]],
        ], ['referencia_externa' => 'app-1', 'comprobante' => ['tipo' => 'boleta']]);

        $id = $this->postJson('/api/ventas', $venta)
            ->assertCreated()
            ->assertJsonPath('data.total', 37.2)
            ->assertJsonPath('data.comprobante.numero_completo', 'B001-1')
            ->assertJsonPath('data.comprobante.estado', 'aceptado')
            ->json('data.comprobante.id');

        // Con boleta la venta ya no se cambia.
        $cobrada = Venta::withoutGlobalScopes()->latest('id')->first();
        $this->putJson("/api/ventas/{$cobrada->id}", [
            'lineas' => [['presentacion_id' => $caja, 'cantidad' => 1]], 'medio_pago_id' => $cobrada->medio_pago_id,
            'recibido' => 100,
        ])->assertJsonValidationErrors('venta');

        // El comprobante declara exactamente lo que se cobró.
        $this->getJson("/api/comprobantes/{$id}")
            ->assertJsonPath('data.totales.total', 37.2)
            ->assertJsonPath('data.cliente.nombre', 'CLIENTES VARIOS')
            ->assertJsonPath('data.detalles.0.descripcion', 'Galleta - Caja x 48')
            ->assertJsonPath('data.detalles.0.total', 34)
            ->assertJsonPath('data.detalles.1.descripcion', 'Arroz a granel')
            ->assertJsonPath('data.detalles.1.unidad', 'KGM')
            ->assertJsonPath('data.detalles.1.cantidad', 0.25)
            ->assertJsonPath('data.detalles.1.total', 1.2)
            ->assertJsonPath('data.detalles.2.total', 2);

        // El reintento devuelve lo mismo: ni otra venta ni otra boleta.
        $this->postJson('/api/ventas', $venta)->assertOk()->assertJsonPath('data.comprobante.id', $id);
        $this->assertDatabaseCount('ventas', 1);
        $this->assertDatabaseCount('comprobantes', 1);
        $this->getJson('/api/ventas')->assertJsonPath('data.0.comprobante.numero_completo', 'B001-1');
    }

    public function test_la_boleta_declara_lo_rebajado_y_lo_regalado(): void
    {
        $this->configurar();
        [, $caja] = $this->catalogo();

        $venta = $this->cobro([
            ['presentacion_id' => $caja, 'cantidad' => 1, 'descuento' => ['tipo' => 'monto', 'valor' => 4]],
            ['presentacion_id' => $caja, 'cantidad' => 1, 'regalo' => true],
        ], ['comprobante' => ['tipo' => 'boleta']]);

        // Hay una sola caja: la compra es de una y la otra no alcanza.
        $this->postJson('/api/ventas', $venta)->assertJsonValidationErrors('lineas.1');

        $this->postJson('/api/compras', ['lineas' => [
            ['presentacion_id' => $caja, 'cantidad' => 1, 'costo_unitario' => 27],
        ]])->assertCreated();
        $id = $this->postJson('/api/ventas', $venta)
            ->assertCreated()
            ->assertJsonPath('data.total', 30)
            ->assertJsonPath('data.comprobante.estado', 'aceptado')
            ->json('data.comprobante.id');

        // Se declara lo que se cobró y, aparte, lo regalado como operación gratuita.
        $this->getJson("/api/comprobantes/{$id}")
            ->assertJsonPath('data.totales.total', 30)
            ->assertJsonPath('data.detalles.0.total', 30)
            ->assertJsonPath('data.detalles.1.descripcion', 'Galleta - Caja x 48 (bonificación)')
            ->assertJsonPath('data.detalles.1.afectacion', '15')
            ->assertJsonPath('data.detalles.1.total', 0);
        $this->assertGreaterThan(0, $this->getJson("/api/comprobantes/{$id}")->json('data.totales.gratuitas'));
        $this->get("/api/comprobantes/{$id}/pdf")->assertOk();
    }

    public function test_si_no_se_puede_emitir_tampoco_se_cobra(): void
    {
        [, $caja, $galleta] = $this->catalogo();
        $lineas = [['presentacion_id' => $caja, 'cantidad' => 1]];

        $this->getJson('/api/facturacion/catalogos')
            ->assertJsonPath('data.disponible', false)
            ->assertJsonPath('data.motivo', 'Primero configura tus datos de SUNAT.');
        $this->postJson('/api/ventas', $this->cobro($lineas, ['comprobante' => ['tipo' => 'boleta']]))
            ->assertStatus(422)->assertJsonValidationErrors('configuracion');

        $this->configurar();
        $this->getJson('/api/facturacion/catalogos')
            ->assertJsonPath('data.disponible', true)
            ->assertJsonPath('data.entorno', 'beta');
        $this->postJson('/api/ventas', $this->cobro($lineas, ['comprobante' => ['tipo' => 'factura']]))
            ->assertStatus(422)->assertJsonValidationErrors('cliente.num_doc');

        // No quedó venta, ni salió stock, ni se gastó numeración.
        $this->assertDatabaseCount('ventas', 0);
        $this->assertDatabaseCount('comprobantes', 0);
        $this->assertDatabaseHas('series', ['serie' => 'F001', 'ultimo_numero' => 0]);
        $this->getJson("/api/productos/{$galleta}")->assertJsonPath('data.stock', 48);
    }

    public function test_una_nota_de_venta_se_puede_convertir_despues(): void
    {
        $this->configurar();
        [, $caja] = $this->catalogo();
        $venta = $this->postJson('/api/ventas', $this->cobro([['presentacion_id' => $caja, 'cantidad' => 1]]))
            ->assertCreated()->assertJsonPath('data.comprobante', null)->json('data.id');
        $ruta = "/api/ventas/{$venta}/comprobante";
        $boleta = ['comprobante' => ['tipo' => 'boleta', 'cliente' => ['num_doc' => '45678912', 'nombre' => 'Ana']]];

        // SUNAT la rechaza: se puede emitir otra.
        $this->sunat->estado = EstadoSunat::Rechazado;
        $this->postJson($ruta, $boleta)->assertOk()->assertJsonPath('data.comprobante.estado', 'rechazado');
        $this->sunat->estado = EstadoSunat::Aceptado;
        $this->postJson($ruta, $boleta)->assertOk()->assertJsonPath('data.comprobante.numero_completo', 'B001-2');

        // Pedirla otra vez no duplica, y no puede tener además una factura.
        $this->postJson($ruta, $boleta)->assertOk()->assertJsonPath('data.comprobante.numero_completo', 'B001-2');
        $this->postJson($ruta, ['comprobante' => ['tipo' => 'factura']])
            ->assertStatus(422)->assertJsonValidationErrors('comprobante');
        $this->assertDatabaseCount('comprobantes', 2);

        // Otra bodega no la alcanza.
        $this->como($this->crearDueno('20999999999'));
        $this->postJson($ruta, $boleta)->assertNotFound();
    }

    public function test_la_factura_de_lo_fiado_pide_cuando_pagan(): void
    {
        $this->configurar();
        [, $caja] = $this->catalogo();
        $factura = ['tipo' => 'factura', 'cliente' => ['num_doc' => '20123456789', 'nombre' => 'CLIENTE SAC']];
        $fiada = fn (array $comprobante) => $this->cobro(
            [['presentacion_id' => $caja, 'cantidad' => 1]],
            ['comprobante' => $comprobante],
            'fiado',
        );

        $this->postJson('/api/ventas', $fiada($factura))
            ->assertStatus(422)->assertJsonValidationErrors('comprobante.vence');

        $id = $this->postJson('/api/ventas', $fiada([...$factura, 'vence' => today()->addWeek()->toDateString()]))
            ->assertCreated()
            ->assertJsonPath('data.cliente', 'CLIENTE SAC')
            ->json('data.comprobante.id');

        $this->getJson("/api/comprobantes/{$id}")
            ->assertJsonPath('data.forma_pago', 'credito')
            ->assertJsonPath('data.cuotas.0.monto', 34);
    }

    public function test_sin_permiso_de_emitir_solo_hay_nota_de_venta(): void
    {
        $this->configurar();
        [, $caja] = $this->catalogo();
        $lineas = [['presentacion_id' => $caja, 'cantidad' => 1]];
        $rol = $this->postJson('/api/roles', ['nombre' => 'Mostrador', 'permisos' => ['ventas.crear']])->json('data.id');
        $pago = $this->cobro($lineas);

        $this->como(User::factory()->create([
            'empresa_id' => $this->dueno->empresa_id, 'rol' => 'vendedor', 'rol_id' => $rol,
        ]));

        $this->postJson('/api/ventas', [...$pago, 'comprobante' => ['tipo' => 'boleta']])
            ->assertStatus(422)->assertJsonValidationErrors('comprobante');
        $venta = $this->postJson('/api/ventas', $pago)->assertCreated()->json('data.id');
        $this->postJson("/api/ventas/{$venta}/comprobante", ['comprobante' => ['tipo' => 'boleta']])->assertForbidden();
    }

    public function test_anular_una_venta_con_boleta_emite_su_nota_de_credito(): void
    {
        $this->configurar();
        [, $caja, $galleta] = $this->catalogo();
        $venta = $this->postJson('/api/ventas', $this->cobro(
            [['presentacion_id' => $caja, 'cantidad' => 1]],
            ['comprobante' => ['tipo' => 'boleta']],
        ))->assertCreated()->json('data.id');
        $ruta = "/api/ventas/{$venta}/anular";

        // SUNAT rechaza la nota: la venta queda anulada y se puede reintentar.
        $this->sunat->estado = EstadoSunat::Rechazado;
        $this->postJson($ruta, ['motivo' => 'Devolución'])
            ->assertOk()
            ->assertJsonPath('data.anulada.motivo', 'Devolución')
            ->assertJsonPath('data.comprobante.numero_completo', 'B001-1')
            ->assertJsonPath('data.comprobante.nota_credito.numero_completo', 'BC01-1')
            ->assertJsonPath('data.comprobante.nota_credito.estado', 'rechazado');

        $this->sunat->estado = EstadoSunat::Aceptado;
        $this->postJson($ruta, ['motivo' => 'Devolución'])
            ->assertOk()
            ->assertJsonPath('data.comprobante.nota_credito.numero_completo', 'BC01-2')
            ->assertJsonPath('data.comprobante.nota_credito.estado', 'aceptado');
        $this->postJson($ruta, ['motivo' => 'Devolución'])->assertOk();

        $this->assertDatabaseCount('comprobantes', 3);
        // El stock volvió una sola vez.
        $this->getJson("/api/productos/{$galleta}")->assertJsonPath('data.stock', 48);
    }

    public function test_cada_producto_se_declara_con_su_tipo_de_igv(): void
    {
        $this->configurar();
        [$arroz, $caja] = $this->catalogo();
        $producto = $this->getJson("/api/productos/{$arroz}")
            ->assertJsonPath('data.tipo_igv', 'gravado')->json('data');

        $this->putJson("/api/productos/{$arroz}", [
            'nombre' => $producto['nombre'],
            'categoria_id' => $producto['categoria']['id'],
            'unidad_base' => $producto['unidad_base'],
            'tipo_igv' => 'exonerado',
            'presentaciones' => $producto['presentaciones'],
        ])->assertOk()->assertJsonPath('data.tipo_igv', 'exonerado');

        $venta = $this->postJson('/api/ventas', $this->cobro([
            ['presentacion_id' => $caja, 'cantidad' => 1],
            ['producto_id' => $arroz, 'suelto' => ['modo' => 'medida', 'valor' => 1]],
        ], ['comprobante' => ['tipo' => 'boleta']]))->assertCreated();
        $id = $venta->json('data.comprobante.id');

        // La caja (S/ 34) lleva IGV; el kilo de arroz (S/ 4.20) no.
        $this->getJson("/api/comprobantes/{$id}")
            ->assertJsonPath('data.totales.total', 38.2)
            ->assertJsonPath('data.totales.gravadas', 28.81)
            ->assertJsonPath('data.totales.igv', 5.19)
            ->assertJsonPath('data.totales.exoneradas', 4.2)
            ->assertJsonPath('data.detalles.1.afectacion', '20')
            ->assertJsonPath('data.venta_id', $venta->json('data.id'));
    }

    public function test_no_se_anula_mientras_sunat_no_reciba_el_comprobante(): void
    {
        $this->configurar();
        [, $caja, $galleta] = $this->catalogo();
        $this->sunat->estado = EstadoSunat::Error;
        $venta = $this->postJson('/api/ventas', $this->cobro(
            [['presentacion_id' => $caja, 'cantidad' => 1]],
            ['comprobante' => ['tipo' => 'boleta']],
        ))->json('data.id');

        $this->postJson("/api/ventas/{$venta}/anular", ['motivo' => 'x'])
            ->assertStatus(422)->assertJsonValidationErrors('comprobante');

        $this->getJson("/api/productos/{$galleta}")->assertJsonPath('data.stock', 0);
        $this->getJson("/api/ventas/{$venta}")->assertJsonPath('data.anulada', null);
    }

    /**
     * Arroz a granel (con un saco comprado) y galletas (con una caja).
     *
     * @return array{int, int, int} id del arroz, de la caja de galletas y de las galletas
     */
    private function catalogo(): array
    {
        $categoria = $this->postJson('/api/clasificaciones', ['tipo' => 'categoria', 'nombre' => 'Abarrotes'])
            ->json('data.id');
        $crear = fn (string $nombre, string $unidad, array $presentaciones) => $this->postJson('/api/productos', [
            'nombre' => $nombre, 'categoria_id' => $categoria, 'unidad_base' => $unidad,
            'presentaciones' => array_map(fn (array $p) => [
                'nombre' => $p[0], 'factor' => $p[1], 'precio_venta' => $p[2],
                'se_compra' => $p[1] > 1, 'se_vende' => true,
            ], $presentaciones),
        ])->assertCreated()->json('data');

        $arroz = $crear('Arroz a granel', 'kilogramo', [['Kilo', 1, 4.2], ['¼ kg', 0.25, 1.2], ['Saco 50 kg', 50, 185]]);
        $galleta = $crear('Galleta', 'unidad', [['Unidad', 1, 0.8], ['Caja x 48', 48, 34]]);
        $empaque = fn (array $producto, string $nombre) => collect($producto['presentaciones'])->firstWhere('nombre', $nombre)['id'];

        $this->postJson('/api/compras', ['lineas' => [
            ['presentacion_id' => $empaque($arroz, 'Saco 50 kg'), 'cantidad' => 1, 'costo_unitario' => 165],
            ['presentacion_id' => $empaque($galleta, 'Caja x 48'), 'cantidad' => 1, 'costo_unitario' => 27],
        ]])->assertCreated();

        return [$arroz['id'], $empaque($galleta, 'Caja x 48'), $galleta['id']];
    }

    /** @return array<string, mixed> lo que manda la app al cobrar */
    private function cobro(array $lineas, array $extra = [], string $medio = 'efectivo'): array
    {
        $id = collect($this->getJson('/api/medios-pago')->json('data'))
            ->first(fn (array $m) => strcasecmp($m['nombre'], $medio) === 0)['id'];

        return ['medio_pago_id' => $id, 'recibido' => 100, 'lineas' => $lineas, ...$extra];
    }

    public function test_cada_empresa_solo_puede_escuchar_su_canal(): void
    {
        config(['broadcasting.default' => 'reverb']);
        require base_path('routes/channels.php');

        $propio = "private-empresa.{$this->dueno->empresa_id}";
        $ajeno = 'private-empresa.'.($this->dueno->empresa_id + 1);

        $this->postJson('/api/broadcasting/auth', ['channel_name' => $propio, 'socket_id' => '1.1'])
            ->assertOk()->assertJsonStructure(['auth']);
        $this->postJson('/api/broadcasting/auth', ['channel_name' => $ajeno, 'socket_id' => '1.1'])
            ->assertForbidden();
    }
}
