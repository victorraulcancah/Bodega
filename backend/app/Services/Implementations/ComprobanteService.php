<?php

namespace App\Services\Implementations;

use App\Enums\EntornoSunat;
use App\Enums\TipoComprobante;
use App\Enums\TipoPago;
use App\Models\Comprobante;
use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use App\Models\Movimiento;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\ComprobanteRepositoryInterface;
use App\Repositories\Interfaces\ConfiguracionSunatRepositoryInterface;
use App\Repositories\Interfaces\SerieRepositoryInterface;
use App\Services\Facturacion\CalculadoraComprobante;
use App\Services\Facturacion\FabricaDocumentoGreenter;
use App\Services\Interfaces\ComprobanteServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\PlanServiceInterface;
use App\Services\Interfaces\SunatGatewayInterface;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use Throwable;

class ComprobanteService implements ComprobanteServiceInterface
{
    public function __construct(
        private readonly ComprobanteRepositoryInterface $comprobantes,
        private readonly ConfiguracionSunatRepositoryInterface $configuraciones,
        private readonly SerieRepositoryInterface $series,
        private readonly CalculadoraComprobante $calculadora,
        private readonly FabricaDocumentoGreenter $fabrica,
        private readonly SunatGatewayInterface $sunat,
        private readonly NotificadorInterface $notificador,
        private readonly PlanServiceInterface $planes,
    ) {}

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->comprobantes->paginar($filtros, $porPagina);
    }

    public function detalle(Comprobante $comprobante): Comprobante
    {
        return $this->comprobantes->cargarDetalle($comprobante);
    }

    public function emitir(User $usuario, array $data): Comprobante
    {
        $tipo = TipoComprobante::desdeClave($data['tipo']);
        $calculo = $this->calculadora->calcular($data['detalles']);
        $cliente = $this->cliente($tipo, $data['cliente'] ?? [], $calculo['totales']['total']);
        $credito = ($data['forma_pago'] ?? 'contado') === 'credito';

        if ($credito) {
            $this->validarCuotas($data['cuotas'] ?? [], $calculo['totales']['total']);
        }

        return $this->entregar($this->registrar($usuario, $tipo, $data, null, [
            ...$cliente,
            ...$calculo['totales'],
            'moneda' => $data['moneda'] ?? 'PEN',
            'forma_pago' => $credito ? 'credito' : 'contado',
            'cuotas' => $credito ? $data['cuotas'] : null,
        ], $calculo['lineas']));
    }

    public function emitirNota(User $usuario, array $data): Comprobante
    {
        // Si la app reintenta, se devuelve la nota ya creada antes de revisar saldos.
        if ($existente = $this->yaEmitido($usuario, $data)) {
            return $existente;
        }

        $tipo = TipoComprobante::desdeClave($data['tipo']);
        $afectado = $this->comprobanteAfectado((int) $data['comprobante_id']);
        $motivos = config($tipo === TipoComprobante::NotaCredito ? 'facturacion.motivos_credito' : 'facturacion.motivos_debito');
        $motivo = $data['motivo_codigo'];

        if (! isset($motivos[$motivo])) {
            throw ValidationException::withMessages(['motivo_codigo' => 'El motivo no es válido para este tipo de nota.']);
        }

        // Sin detalle: la nota de crédito repite todo el comprobante (anulación o devolución total).
        $items = $data['detalles'] ?? null;

        if ($items === null) {
            if ($tipo !== TipoComprobante::NotaCredito || ! in_array($motivo, ['01', '02', '06'], true)) {
                throw ValidationException::withMessages(['detalles' => 'Indica el detalle de la nota.']);
            }

            $items = $this->itemsDe($afectado);
        }

        $calculo = $this->calculadora->calcular($items);

        $nota = DB::transaction(function () use ($usuario, $tipo, $data, $afectado, $motivo, $motivos, $calculo) {
            if ($tipo === TipoComprobante::NotaCredito) {
                // Bloquea el original para que dos notas simultáneas no superen su importe.
                Comprobante::whereKey($afectado->id)->lockForUpdate()->first();
                $saldo = round($afectado->total - $this->comprobantes->totalAcreditado($afectado), 2);

                if (round($calculo['totales']['total'], 2) > $saldo) {
                    throw ValidationException::withMessages([
                        'detalles' => "La nota supera el saldo del comprobante ({$afectado->moneda} ".number_format($saldo, 2).').',
                    ]);
                }
            }

            return $this->registrar($usuario, $tipo, $data, $afectado, [
                'cliente_tipo_doc' => $afectado->cliente_tipo_doc,
                'cliente_num_doc' => $afectado->cliente_num_doc,
                'cliente_nombre' => $afectado->cliente_nombre,
                'cliente_direccion' => $afectado->cliente_direccion,
                ...$calculo['totales'],
                'moneda' => $afectado->moneda,
                'afectado_id' => $afectado->id,
                'motivo_codigo' => $motivo,
                'motivo_descripcion' => $data['motivo_descripcion'] ?? $motivos[$motivo],
            ], $calculo['lineas']);
        });

        // SUNAT se llama con la nota ya guardada, sin mantener bloqueos abiertos.
        return $this->entregar($nota);
    }

    public function enviar(Comprobante $comprobante): Comprobante
    {
        $candado = Cache::lock("sunat:comprobante:{$comprobante->id}", 120);

        if (! $candado->get()) {
            throw ValidationException::withMessages(['estado' => 'Este comprobante se está enviando en este momento.']);
        }

        try {
            $comprobante->refresh();

            if (! $comprobante->estado->sePuedeEnviar()) {
                throw ValidationException::withMessages([
                    'estado' => "El comprobante ya está {$comprobante->estado->value}: no se puede reenviar.",
                ]);
            }

            $config = $this->configuracion($comprobante->empresa_id);

            if ($config->entorno !== $comprobante->entorno) {
                throw ValidationException::withMessages([
                    'configuracion' => "El comprobante es de {$comprobante->entorno->value} y tu configuración está en {$config->entorno->value}.",
                ]);
            }

            $respuesta = $this->sunat->enviar($comprobante->nombre_archivo, $comprobante->xml, $comprobante->empresa, $config);

            $this->comprobantes->actualizar($comprobante, [
                'estado' => $respuesta->estado,
                'sunat_codigo' => $respuesta->codigo,
                'sunat_mensaje' => $respuesta->mensaje,
                'sunat_notas' => $respuesta->notas,
                'cdr' => $respuesta->cdr,
                'enviado_at' => now(),
            ]);
        } finally {
            $candado->release();
        }

        $this->notificador->comprobanteActualizado($comprobante);

        return $this->detalle($comprobante);
    }

    public function registrarDeVenta(User $usuario, Venta $venta, array $data): Comprobante
    {
        $tipo = TipoComprobante::desdeClave($data['tipo']);
        $venta->loadMissing('lineas');
        $calculo = $this->calculadora->calcular(
            $venta->lineas->map(fn (Movimiento $linea) => $this->itemDeVenta($linea))->all(),
        );
        $total = $calculo['totales']['total'];

        $pedido = $data['cliente'] ?? [];
        // El nombre de quien se lo llevó fiado ya sirve.
        $pedido['nombre'] ??= $venta->cliente;

        // SUNAT pide las cuotas en las facturas; a las boletas no se las exige.
        $porPagar = round($total - $venta->abonos()->sum('monto'), 2);
        $credito = $tipo === TipoComprobante::Factura && $venta->medio_pago_tipo === TipoPago::Credito
            && $porPagar > 0;

        if ($credito && blank($data['vence'] ?? null)) {
            throw ValidationException::withMessages(['comprobante.vence' => 'Indica cuándo pagará lo fiado.']);
        }

        return $this->registrar($usuario, $tipo, [], null, [
            ...$this->cliente($tipo, $pedido, $total),
            ...$calculo['totales'],
            'venta_id' => $venta->id,
            'moneda' => 'PEN',
            'forma_pago' => $credito ? 'credito' : 'contado',
            'cuotas' => $credito ? [['fecha' => $data['vence'], 'monto' => $porPagar]] : null,
        ], $calculo['lineas']);
    }

    public function emitirDeVenta(User $usuario, Venta $venta, array $data): Comprobante
    {
        $comprobante = DB::transaction(function () use ($usuario, $venta, $data) {
            // Dos pedidos a la vez no sacan dos comprobantes de la misma venta.
            Venta::whereKey($venta->id)->lockForUpdate()->first();
            $vigente = $this->comprobantes->vigenteDeVenta($venta->id);

            if ($vigente === null) {
                return $this->registrarDeVenta($usuario, $venta, $data);
            }

            if ($vigente->tipo_doc->clave() !== $data['tipo']) {
                throw ValidationException::withMessages([
                    'comprobante' => "Esta venta ya tiene el comprobante {$vigente->numeroCompleto()}.",
                ]);
            }

            return $vigente;
        });

        if ($comprobante->wasRecentlyCreated) {
            $this->intentarEnvio($comprobante);
        }

        return $this->detalle($comprobante);
    }

    public function registrarAnulacion(User $usuario, Venta $venta, string $motivo): ?Comprobante
    {
        $vigente = $this->comprobantes->vigenteDeVenta($venta->id);

        if ($vigente === null) {
            return null;
        }

        // La nota solo vale sobre algo que SUNAT ya aceptó.
        if (! $vigente->estado->esValido()) {
            throw ValidationException::withMessages([
                'comprobante' => "Primero envía {$vigente->numeroCompleto()} a SUNAT: aún no está aceptado.",
            ]);
        }

        if (! $usuario->puede('comprobantes.emitir')) {
            throw ValidationException::withMessages([
                'comprobante' => 'La venta tiene comprobante: anularla necesita permiso para emitir notas.',
            ]);
        }

        // Evita dos notas por el mismo importe.
        Comprobante::whereKey($vigente->id)->lockForUpdate()->first();
        $acreditado = $this->comprobantes->totalAcreditado($vigente);

        if ($acreditado >= $vigente->total - 0.001) {
            return null;
        }

        if ($acreditado > 0) {
            throw ValidationException::withMessages([
                'comprobante' => "{$vigente->numeroCompleto()} ya tiene una nota de crédito parcial.",
            ]);
        }

        $vigente = $this->comprobantes->cargarDetalle($vigente);
        $calculo = $this->calculadora->calcular($this->itemsDe($vigente));

        return $this->registrar($usuario, TipoComprobante::NotaCredito, [], $vigente, [
            'cliente_tipo_doc' => $vigente->cliente_tipo_doc,
            'cliente_num_doc' => $vigente->cliente_num_doc,
            'cliente_nombre' => $vigente->cliente_nombre,
            'cliente_direccion' => $vigente->cliente_direccion,
            ...$calculo['totales'],
            'moneda' => $vigente->moneda,
            'afectado_id' => $vigente->id,
            'motivo_codigo' => '01',
            'motivo_descripcion' => mb_substr($motivo, 0, 250),
        ], $calculo['lineas']);
    }

    public function intentarEnvio(Comprobante $comprobante): void
    {
        try {
            $this->enviar($comprobante);
        } catch (Throwable $e) {
            // Ya está guardado y firmado: queda pendiente para reintentar.
            report($e);
        }
    }

    public function situacion(Empresa $empresa): array
    {
        $config = $this->configuraciones->deEmpresa($empresa->id);
        $motivo = $this->impedimento($empresa, $config);

        return [
            'disponible' => $motivo === null,
            'motivo' => $motivo,
            'entorno' => $config?->entorno->value,
        ];
    }

    /** Por qué la bodega no puede emitir, si es que no puede. */
    private function impedimento(Empresa $empresa, ?ConfiguracionSunat $config): ?string
    {
        return match (true) {
            $config === null => 'Primero configura tus datos de SUNAT.',
            $empresa->ruc === null => 'Tu empresa no tiene RUC registrado.',
            $config->certificado_vence->endOfDay()->isPast() => 'Tu certificado digital venció. Sube uno nuevo.',
            default => null,
        };
    }

    /**
     * Una línea cobrada, tal como se declara: el precio sale de lo que se pagó.
     *
     * @return array<string, mixed>
     */
    private function itemDeVenta(Movimiento $linea): array
    {
        $empaque = $linea->suelto || $linea->presentacion_nombre === 'Unidad'
            ? ''
            : " - {$linea->presentacion_nombre}";

        $tipoIgv = $linea->tipo_igv ?? 'gravado';
        $item = [
            'descripcion' => $linea->producto_nombre.$empaque,
            'unidad' => $linea->codigo_sunat ?? 'NIU',
            'cantidad' => $linea->cantidad,
            // Con descuento, lo que se declara es lo que se cobra.
            'precio' => $linea->importe / $linea->cantidad,
            'tipo_igv' => $tipoIgv,
        ];

        if (! $linea->regalo) {
            return $item;
        }

        // Lo regalado se declara como operación gratuita (bonificación), con su
        // valor referencial sin IGV.
        $unitario = $linea->descuento / $linea->cantidad;

        return [
            ...$item,
            'descripcion' => $item['descripcion'].' (bonificación)',
            'afectacion' => match ($tipoIgv) {
                'exonerado' => '21',
                'inafecto' => '31',
                default => '15',
            },
            'valor_gratuito' => $tipoIgv === 'gravado'
                ? round($unitario / (1 + (float) config('facturacion.igv')), 10)
                : $unitario,
        ];
    }

    /** Envía lo recién creado; un reintento de la app devuelve lo que ya había. */
    private function entregar(Comprobante $comprobante): Comprobante
    {
        return $comprobante->wasRecentlyCreated ? $this->enviar($comprobante) : $comprobante;
    }

    /**
     * Numera, firma y guarda en una sola transacción: si algo falla no se gasta
     * el número.
     *
     * @param  array<string, mixed>  $data  lo que pidió el cliente
     * @param  array<string, mixed>  $cabecera
     * @param  array<int, array<string, mixed>>  $lineas
     */
    private function registrar(User $usuario, TipoComprobante $tipo, array $data, ?Comprobante $afectado, array $cabecera, array $lineas): Comprobante
    {
        if ($existente = $this->yaEmitido($usuario, $data)) {
            return $existente;
        }

        $empresa = $usuario->empresa;
        $config = $this->configuraciones->deEmpresa($empresa->id);

        if ($motivo = $this->impedimento($empresa, $config)) {
            throw ValidationException::withMessages(['configuracion' => $motivo]);
        }

        // Las notas que corrigen un comprobante nunca se bloquean; las pruebas (beta) tampoco gastan el plan.
        if ($afectado === null && $config->entorno === EntornoSunat::Produccion) {
            $this->planes->exigir($empresa, 'comprobantes_mes');
        }

        if ($afectado !== null && $afectado->entorno !== $config->entorno) {
            throw ValidationException::withMessages(['comprobante_id' => 'El comprobante pertenece a otro entorno de SUNAT.']);
        }

        // El día lo elige el cliente; la hora es la del momento de emitir.
        $fecha = CarbonImmutable::parse($data['fecha_emision'] ?? today())->setTimeFrom(now());

        try {
            $comprobante = DB::transaction(function () use ($usuario, $empresa, $config, $tipo, $data, $afectado, $cabecera, $lineas, $fecha) {
                $serie = $this->series->tomarSiguiente(
                    $empresa->id,
                    $config->entorno,
                    $tipo,
                    $data['serie'] ?? null,
                    // La serie de una nota empieza igual que la del comprobante que modifica (F o B).
                    $afectado ? substr($afectado->serie, 0, 1) : null,
                );

                if ($serie === null) {
                    throw ValidationException::withMessages(['serie' => 'No hay una serie registrada para este comprobante.']);
                }

                $comprobante = $this->comprobantes->crear([
                    ...$cabecera,
                    'empresa_id' => $empresa->id,
                    'usuario_id' => $usuario->id,
                    'entorno' => $config->entorno,
                    'tipo_doc' => $tipo,
                    'serie' => $serie->serie,
                    'numero' => $serie->ultimo_numero,
                    'fecha_emision' => $fecha,
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                ], $lineas);

                $this->comprobantes->cargarDetalle($comprobante);
                $firmado = $this->sunat->firmar($this->fabrica->crear($comprobante, $empresa, $config), $empresa, $config);

                return $this->comprobantes->actualizar($comprobante, [
                    'xml' => $firmado->xml,
                    'hash' => $firmado->hash,
                    'nombre_archivo' => "{$empresa->ruc}-{$tipo->value}-{$comprobante->numeroCompleto()}",
                ]);
            });
        } catch (UniqueConstraintViolationException $e) {
            // Dos reintentos simultáneos con la misma referencia: gana el primero.
            return $this->yaEmitido($usuario, $data) ?? throw $e;
        }

        return $comprobante;
    }

    /** @param array<string, mixed> $data */
    private function yaEmitido(User $usuario, array $data): ?Comprobante
    {
        if (blank($data['referencia_externa'] ?? null)) {
            return null;
        }

        $existente = $this->comprobantes->porReferencia($usuario->empresa_id, $data['referencia_externa']);

        return $existente ? $this->detalle($existente) : null;
    }

    private function configuracion(int $empresaId): ConfiguracionSunat
    {
        return $this->configuraciones->deEmpresa($empresaId)
            ?? throw ValidationException::withMessages(['configuracion' => 'Primero configura tus datos de SUNAT.']);
    }

    private function comprobanteAfectado(int $id): Comprobante
    {
        $afectado = $this->comprobantes->buscar($id);

        if ($afectado === null || $afectado->tipo_doc->esNota()) {
            throw ValidationException::withMessages(['comprobante_id' => 'No se encontró esa factura o boleta.']);
        }

        if (! $afectado->estado->esValido()) {
            throw ValidationException::withMessages([
                'comprobante_id' => 'Solo se pueden emitir notas sobre comprobantes aceptados por SUNAT.',
            ]);
        }

        return $this->comprobantes->cargarDetalle($afectado);
    }

    /** @return array<int, array<string, mixed>> */
    private function itemsDe(Comprobante $comprobante): array
    {
        return $comprobante->detalles->map(fn ($d) => [
            'codigo' => $d->codigo,
            'descripcion' => $d->descripcion,
            'unidad' => $d->unidad,
            'cantidad' => $d->cantidad,
            'precio' => $d->precio_unitario,
            'afectacion' => $d->afectacion,
            'valor_gratuito' => $d->valor_gratuito,
        ])->all();
    }

    /**
     * @param  array<string, mixed>  $cliente
     * @return array<string, ?string>
     */
    private function cliente(TipoComprobante $tipo, array $cliente, float $total): array
    {
        $numero = trim((string) ($cliente['num_doc'] ?? ''));
        // Si no se indica, se deduce por el largo, como en api-factu.
        $tipoDoc = (string) ($cliente['tipo_doc'] ?? match (strlen($numero)) {
            0, 8 => '1',
            11 => '6',
            default => '4',
        });
        $identificado = $numero !== '' && $numero !== '00000000';

        if ($tipo === TipoComprobante::Factura) {
            if ($tipoDoc !== '6' || ! preg_match('/^\d{11}$/', $numero) || blank($cliente['nombre'] ?? null)) {
                throw ValidationException::withMessages([
                    'cliente.num_doc' => 'La factura necesita el RUC (11 dígitos) y la razón social del cliente.',
                ]);
            }
        } elseif ($total >= config('facturacion.boleta_exige_cliente_desde') && (! $identificado || blank($cliente['nombre'] ?? null))) {
            throw ValidationException::withMessages([
                'cliente.num_doc' => 'Desde S/ '.config('facturacion.boleta_exige_cliente_desde').' la boleta debe identificar al cliente.',
            ]);
        }

        if ($tipoDoc === '1' && $numero !== '' && ! preg_match('/^\d{8}$/', $numero)) {
            throw ValidationException::withMessages(['cliente.num_doc' => 'El DNI debe tener 8 dígitos.']);
        }

        return [
            'cliente_tipo_doc' => $tipoDoc,
            'cliente_num_doc' => $numero === '' ? '00000000' : $numero,
            'cliente_nombre' => filled($cliente['nombre'] ?? null) ? $cliente['nombre'] : 'CLIENTES VARIOS',
            'cliente_direccion' => $cliente['direccion'] ?? null,
        ];
    }

    /** @param array<int, array{fecha: string, monto: float|string}> $cuotas */
    private function validarCuotas(array $cuotas, float $total): void
    {
        $suma = array_sum(array_map(fn (array $c) => (float) $c['monto'], $cuotas));

        if ($cuotas === [] || abs($suma - $total) > 0.009) {
            throw ValidationException::withMessages(['cuotas' => 'Las cuotas deben sumar el total del comprobante.']);
        }
    }
}
