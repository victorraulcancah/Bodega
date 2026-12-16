<?php

namespace App\Services\Implementations;

use App\Enums\TipoCaja;
use App\Enums\TipoContacto;
use App\Enums\TipoMovimiento;
use App\Enums\TipoPago;
use App\Models\Caja;
use App\Models\Compra;
use App\Models\MedioPago;
use App\Models\Movimiento;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use App\Repositories\Interfaces\CompraRepositoryInterface;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\CompraServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Inventario\ErrorInventario;
use App\Services\Inventario\ProcesadorLineas;
use App\Services\Inventario\ReglasInventario;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CompraService implements CompraServiceInterface
{
    public function __construct(
        private readonly CompraRepositoryInterface $compras,
        private readonly ProcesadorLineas $procesador,
        private readonly ReglasInventario $reglas,
        private readonly NotificadorInterface $notificador,
        private readonly ContactoServiceInterface $contactos,
        private readonly CuentaRepositoryInterface $cuentas,
        private readonly ProductoRepositoryInterface $productos,
        private readonly MedioPagoServiceInterface $mediosPago,
        private readonly CajaServiceInterface $cajas,
    ) {}

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->compras->paginar($filtros, $porPagina);
    }

    public function detalle(Compra $compra): Compra
    {
        return $this->compras->cargarDetalle($compra);
    }

    public function cotizar(array $data): array
    {
        $resultados = $this->calcular($data['lineas'], false);

        return ['lineas' => $resultados, 'total' => $this->total($resultados)];
    }

    public function registrar(User $usuario, array $data): Compra
    {
        // Si la app reintenta, se devuelve la compra ya guardada.
        if ($existente = $this->yaRegistrada($usuario, $data)) {
            return $existente;
        }

        $proveedor = isset($data['proveedor_id'])
            ? $this->contactos->exigir(TipoContacto::Proveedor, (int) $data['proveedor_id'], 'proveedor_id')
            : null;
        $credito = (bool) ($data['credito'] ?? false);

        if ($credito && $proveedor === null) {
            throw ValidationException::withMessages(['proveedor_id' => 'Para comprar al crédito elige el proveedor.']);
        }

        $porRecibir = (bool) ($data['por_recibir'] ?? false);
        $pagos = $this->pagos($usuario, $data, $credito);

        try {
            [$compra, $productos] = DB::transaction(function () use ($usuario, $data, $proveedor, $credito, $porRecibir, $pagos) {
                // El turno se toma antes que los productos, igual que al vender.
                $caja = null;
                $conEfectivo = collect($pagos)->contains(fn (array $p) => $p['medio']->tipo === TipoPago::Efectivo);
                if ($conEfectivo && ($data['de_caja'] ?? false)) {
                    $caja = $this->cajas->tomarTurno($usuario) ?? throw ValidationException::withMessages([
                        'de_caja' => 'La caja está cerrada: ábrela o indica que el dinero no salió de ella.',
                    ]);
                }

                $resultados = $this->calcular($data['lineas'], ! $porRecibir);
                $total = $this->total($resultados);
                $pagados = $this->repartir($pagos, $total, $credito);
                $productos = $porRecibir ? [] : $this->procesador->guardarStock($resultados);
                $fecha = now();
                // De la caja sale solo la parte en efectivo.
                $efectivo = round(collect($pagados)->where('tipo', TipoPago::Efectivo->value)->sum('monto'), 2);
                $salida = $caja === null ? null : $this->cajas->registrarAutomatico(
                    $usuario,
                    $caja,
                    TipoCaja::Egreso,
                    $efectivo,
                    mb_substr($proveedor ? "Compra a {$proveedor->nombre}" : 'Compra de mercadería', 0, 150),
                );

                $compra = $this->compras->crear([
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'proveedor_id' => $proveedor?->id,
                    'fecha' => $fecha,
                    'total' => $total,
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                    'medio_pago_id' => count($pagados) === 1 ? $pagados[0]['medio_pago_id'] : null,
                    'medio_pago_nombre' => $pagados === [] ? null : mb_substr(implode(' + ', array_column($pagados, 'nombre')), 0, 60),
                    'medio_pago_tipo' => count($pagados) === 1 ? $pagados[0]['tipo'] : null,
                    'pagos' => $pagados === [] ? null : $pagados,
                    'caja_movimiento_id' => $salida?->id,
                    'por_recibir' => $porRecibir ? $this->loQueFalta($data['lineas'], $resultados) : null,
                    'recibida_el' => $porRecibir ? null : $fecha,
                ], $porRecibir ? [] : $this->movimientos($usuario, $resultados));

                // Al crédito queda por pagar.
                if ($credito) {
                    $this->cuentas->crearDeuda([
                        'empresa_id' => $usuario->empresa_id,
                        'proveedor_id' => $proveedor->id,
                        'compra_id' => $compra->id,
                        'usuario_id' => $usuario->id,
                        'concepto' => "Compra del {$fecha->format('d/m/Y')}",
                        'monto' => round($total - array_sum(array_column($pagados, 'monto')), 2),
                        'fecha' => $fecha,
                        'vence' => $data['vence'] ?? null,
                    ]);
                }

                return [$compra, $productos];
            }, 3);
        } catch (UniqueConstraintViolationException $e) {
            // Dos reintentos a la vez con la misma referencia: gana el primero.
            return $this->yaRegistrada($usuario, $data) ?? throw $e;
        }

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra);
    }

    public function recibir(User $usuario, Compra $compra, array $data = []): Compra
    {
        $productos = DB::transaction(function () use ($usuario, $compra, $data) {
            $compra = $this->compras->bloquear($compra);
            $referencia = $data['referencia_externa'] ?? null;
            $recepciones = $compra->recepciones ?? [];

            if ($compra->anulada_el !== null) {
                $this->fallar('compra', 'Esa compra está anulada.');
            }

            if ($compra->por_recibir === null
                || (filled($referencia) && in_array($referencia, array_column($recepciones, 'referencia'), true))) {
                return [];
            }

            $faltan = $compra->por_recibir;
            $pedido = isset($data['lineas'])
                ? array_column($data['lineas'], 'cantidad', 'indice')
                : array_filter(array_column($faltan, 'cantidad'));
            $llegan = [];

            foreach ($pedido as $indice => $cantidad) {
                $linea = $faltan[$indice] ?? $this->fallar('lineas', 'Esa línea no es de esta compra.');
                $cantidad = (float) $cantidad;

                if ($cantidad > $linea['cantidad'] + 0.0005) {
                    $this->fallar('lineas', "{$linea['producto']}: solo faltan {$linea['cantidad']} por llegar.");
                }

                $todo = abs($cantidad - $linea['cantidad']) < 0.0005;
                $costo = $todo ? $linea['costo_total'] : round($linea['costo_total'] * $cantidad / $linea['cantidad'], 2);

                $llegan[] = ['presentacion_id' => $linea['presentacion_id'], 'cantidad' => $cantidad, 'costo_total' => $costo];
                $faltan[$indice]['pedido'] ??= $linea['cantidad'];
                $faltan[$indice]['cantidad'] = $todo ? 0 : round($linea['cantidad'] - $cantidad, 3);
                $faltan[$indice]['costo_total'] = round($linea['costo_total'] - $costo, 2);
            }

            if ($llegan === []) {
                $this->fallar('lineas', 'Escribe cuánto llegó.');
            }

            $resultados = $this->calcular($llegan, true);
            $productos = $this->procesador->guardarStock($resultados);
            $completa = collect($faltan)->every(fn (array $l) => $l['cantidad'] <= 0);

            $this->compras->agregarLineas($compra, $this->movimientos($usuario, $resultados));
            $this->compras->actualizar($compra, [
                'por_recibir' => $completa ? null : $faltan,
                'recibida_el' => $completa ? now() : null,
                'recepciones' => [...$recepciones, [
                    'referencia' => $referencia,
                    'fecha' => now()->format('Y-m-d H:i:s'),
                    'usuario_id' => $usuario->id,
                ]],
            ]);

            return $productos;
        }, 3);

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra->refresh());
    }

    public function finalizar(User $usuario, Compra $compra, array $data): Compra
    {
        DB::transaction(function () use ($usuario, $compra, $data) {
            $caja = $this->cajaParaReembolso($usuario, $data['reembolso'] ?? null);
            $compra = $this->compras->bloquear($compra);

            if ($compra->anulada_el !== null) {
                $this->fallar('compra', 'Esa compra está anulada.');
            }

            if ($compra->por_recibir === null) {
                // Ya se cerró: es un reintento.
                if (! empty($compra->no_llego)) {
                    return;
                }

                $this->fallar('compra', 'Esa compra ya llegó completa.');
            }

            $faltan = collect($compra->por_recibir)->filter(fn (array $l) => $l['cantidad'] > 0)->values();
            $valor = round($faltan->sum('costo_total'), 2);
            $devolucion = $this->ajustarDinero($usuario, $compra, $valor, $data['reembolso'] ?? null, $caja);

            $this->compras->actualizar($compra, [
                'total' => round($compra->total - $valor, 2),
                'por_recibir' => null,
                'recibida_el' => now(),
                'no_llego' => $faltan->map(fn (array $l) => [
                    'producto' => $l['producto'],
                    'presentacion' => $l['presentacion'],
                    'cantidad' => $l['cantidad'],
                    'importe' => $l['costo_total'],
                ])->all(),
                'devoluciones' => [...($compra->devoluciones ?? []), [
                    ...$devolucion,
                    'tipo' => 'no_llego',
                    'motivo' => $data['motivo'],
                ]],
            ]);
        }, 3);

        return $this->detalle($compra->refresh());
    }

    public function devolver(User $usuario, Compra $compra, array $data): Compra
    {
        $productos = DB::transaction(function () use ($usuario, $compra, $data) {
            // El turno se toma antes que los productos, igual que al vender.
            $caja = $this->cajaParaReembolso($usuario, $data['reembolso'] ?? null);
            $compra = $this->compras->bloquear($compra);
            $referencia = $data['referencia_externa'] ?? null;
            $anteriores = $compra->devoluciones ?? [];

            if ($compra->anulada_el !== null) {
                $this->fallar('compra', 'Esa compra está anulada.');
            }

            if (filled($referencia) && in_array($referencia, array_column($anteriores, 'referencia'), true)) {
                return [];
            }

            $lineas = $compra->lineas()->get()->keyBy('id');
            $productos = $this->productos->porIds($lineas->pluck('producto_id')->unique()->all(), true);
            $yaDevuelto = collect($anteriores)->flatMap(fn (array $d) => $d['lineas'] ?? []);
            $tocados = [];
            $filas = [];
            $detalle = [];
            $valor = 0.0;

            foreach ($data['lineas'] as $pedida) {
                $linea = $lineas->get((int) $pedida['linea_id'])
                    ?? $this->fallar('lineas', 'Esa línea no es de esta compra.');
                $cantidad = (float) $pedida['cantidad'];
                $queda = round($linea->cantidad - $yaDevuelto->where('linea_id', $linea->id)->sum('cantidad'), 3);

                if ($cantidad > $queda + 0.0005) {
                    $this->fallar('lineas', "{$linea->producto_nombre}: de esta compra puedes devolver hasta {$queda}.");
                }

                $unidades = round($linea->unidades_base * $cantidad / $linea->cantidad, 3);
                $importe = round($linea->importe * $cantidad / $linea->cantidad, 2);
                $producto = $productos->get($linea->producto_id);

                try {
                    $this->reglas->retirar($producto, $unidades, $importe);
                } catch (ErrorInventario) {
                    $this->fallar('lineas', "{$producto->nombre}: ya no tienes esa cantidad en stock para devolverla.");
                }

                $tocados[$producto->id] = $producto;
                $valor = round($valor + $importe, 2);
                $detalle[] = ['linea_id' => $linea->id, 'cantidad' => $cantidad];
                $filas[] = [
                    ...$linea->only([
                        'empresa_id', 'producto_id', 'compra_id', 'producto_nombre', 'presentacion_nombre',
                        'codigo_sunat', 'tipo_igv', 'suelto',
                    ]),
                    'cantidad' => $cantidad,
                    'unidades_base' => $unidades,
                    'importe' => $importe,
                    'usuario_id' => $usuario->id,
                    'tipo' => TipoMovimiento::AnulacionCompra,
                    'fecha' => now(),
                    'stock_resultante' => $producto->stock,
                    'motivo' => mb_substr("Devolución: {$data['motivo']}", 0, 150),
                ];
            }

            foreach ($tocados as $producto) {
                $this->productos->guardar($producto);
            }

            $this->productos->anotarMovimientos($filas);
            $devolucion = $this->ajustarDinero($usuario, $compra, $valor, $data['reembolso'] ?? null, $caja);

            $this->compras->actualizar($compra, [
                'total' => round($compra->total - $valor, 2),
                'devoluciones' => [...$anteriores, [
                    ...$devolucion,
                    'tipo' => 'devolucion',
                    'motivo' => $data['motivo'],
                    'referencia' => $referencia,
                    'lineas' => $detalle,
                ]],
            ]);

            return array_values($tocados);
        }, 3);

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra->refresh());
    }

    public function reembolso(User $usuario, Compra $compra, array $data): Compra
    {
        DB::transaction(function () use ($usuario, $compra, $data) {
            $caja = $this->cajaParaReembolso($usuario, $data);
            $compra = $this->compras->bloquear($compra);
            $devoluciones = $compra->devoluciones ?? [];
            $pendiente = round(collect($devoluciones)->whereNull('reembolso')->sum('por_cobrar'), 2);

            // Nada pendiente: es un reintento.
            if ($pendiente <= 0) {
                return;
            }

            $recibido = $this->recibirPlata($usuario, $pendiente, $data, $caja);

            $this->compras->actualizar($compra, [
                'devoluciones' => array_map(
                    fn (array $d) => $d['reembolso'] === null && $d['por_cobrar'] > 0 ? [...$d, 'reembolso' => $recibido] : $d,
                    $devoluciones,
                ),
            ]);
        }, 3);

        return $this->detalle($compra->refresh());
    }

    /**
     * Lo que no llegó o se devuelve primero baja la deuda; lo que ya se había
     * pagado queda por cobrarle al proveedor, o entra ahora si ya lo devolvió.
     *
     * @param  array{medio_pago_id: int, a_caja?: bool}|null  $reembolso
     * @return array<string, mixed>
     */
    private function ajustarDinero(User $usuario, Compra $compra, float $valor, ?array $reembolso, ?Caja $caja): array
    {
        $deuda = $compra->deuda()->lockForUpdate()->first();
        $baja = 0.0;

        if ($deuda !== null && $deuda->anulada_el === null) {
            $abonado = round($deuda->abonos()->whereNull('anulado_el')->sum('monto'), 2);
            $baja = round(min($valor, max(0, $deuda->monto - $abonado)), 2);
            $queda = round($deuda->monto - $baja, 2);
            $deuda->update(['monto' => $queda, 'anulada_el' => $queda < 0.005 ? now() : null]);
        }

        $porCobrar = round($valor - $baja, 2);

        return [
            'fecha' => now()->format('Y-m-d H:i:s'),
            'usuario_id' => $usuario->id,
            'valor' => $valor,
            'de_deuda' => $baja,
            'por_cobrar' => $porCobrar,
            'reembolso' => $porCobrar > 0 && $reembolso !== null
                ? $this->recibirPlata($usuario, $porCobrar, $reembolso, $caja)
                : null,
        ];
    }

    private function cajaParaReembolso(User $usuario, ?array $reembolso): ?Caja
    {
        if ($reembolso === null || ! ($reembolso['a_caja'] ?? false)) {
            return null;
        }

        return $this->cajas->tomarTurno($usuario)
            ?? $this->fallar('a_caja', 'La caja está cerrada: ábrela o indica que el dinero no entró a ella.');
    }

    /** @return array<string, mixed> */
    private function recibirPlata(User $usuario, float $monto, array $reembolso, ?Caja $caja): array
    {
        $medio = $this->mediosPago->paraCobrar($usuario, (int) $reembolso['medio_pago_id']);

        if ($medio->tipo === TipoPago::Credito) {
            $this->fallar('medio_pago_id', 'Elige con qué te lo devolvió.');
        }

        $movimiento = $caja !== null && $medio->tipo === TipoPago::Efectivo
            ? $this->cajas->registrarAutomatico($usuario, $caja, TipoCaja::Ingreso, $monto, 'Devolución de un proveedor')
            : null;

        return [
            'medio' => $medio->nombre,
            'caja_movimiento_id' => $movimiento?->id,
            'fecha' => now()->format('Y-m-d H:i:s'),
        ];
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }

    public function anular(User $usuario, Compra $compra, string $motivo): Compra
    {
        $productos = DB::transaction(function () use ($usuario, $compra, $motivo) {
            $compra = $this->compras->bloquear($compra);

            if ($compra->anulada_el !== null) {
                return [];
            }

            if (! empty($compra->devoluciones)) {
                throw ValidationException::withMessages([
                    'compra' => 'Esta compra ya tiene devoluciones o se cerró incompleta: no se puede anular entera.',
                ]);
            }

            $deuda = $compra->deuda;

            if ($deuda?->abonos()->whereNull('anulado_el')->exists()) {
                throw ValidationException::withMessages([
                    'compra' => 'Tiene pagos registrados: anúlalos primero en Cuentas por pagar.',
                ]);
            }

            // Lo pagado con efectivo de la caja vuelve a ella.
            if ($compra->movimientoCaja !== null) {
                $this->cajas->revertirMovimiento($usuario, $compra->movimientoCaja, $compra->movimientoCaja->monto, 'Compra anulada');
            }

            $lineas = $compra->lineas()->get();
            $productos = $this->productos->porIds($lineas->pluck('producto_id')->unique()->all(), true);

            $filas = $lineas->map(function (Movimiento $linea) use ($usuario, $productos, $motivo) {
                $producto = $productos->get($linea->producto_id);

                try {
                    $this->reglas->retirar($producto, $linea->unidades_base, $linea->importe);
                } catch (ErrorInventario $e) {
                    throw ValidationException::withMessages(['compra' => "{$producto->nombre}: {$e->getMessage()}"]);
                }

                return [
                    ...$linea->only([
                        'empresa_id', 'producto_id', 'compra_id', 'producto_nombre', 'presentacion_nombre',
                        'codigo_sunat', 'tipo_igv', 'cantidad', 'unidades_base', 'importe', 'suelto',
                    ]),
                    'usuario_id' => $usuario->id,
                    'tipo' => TipoMovimiento::AnulacionCompra,
                    'fecha' => now(),
                    'stock_resultante' => $producto->stock,
                    'motivo' => $motivo,
                ];
            });

            foreach ($productos as $producto) {
                $this->productos->guardar($producto);
            }

            $this->productos->anotarMovimientos($filas->all());

            if ($deuda !== null) {
                $this->cuentas->anularDeuda($deuda);
            }

            $this->compras->actualizar($compra, [
                'anulada_el' => now(),
                'anulada_por' => $usuario->id,
                'motivo_anulacion' => $motivo,
            ]);

            return $productos->values()->all();
        }, 3);

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($compra->refresh());
    }

    /**
     * Con qué se paga. `medio_pago_id` es pagarla entera con uno solo (monto null).
     *
     * @return array<int, array{medio: MedioPago, monto: float|null}>
     */
    private function pagos(User $usuario, array $data, bool $credito): array
    {
        $pedidos = $data['pagos']
            ?? (! $credito && isset($data['medio_pago_id']) ? [['medio_pago_id' => $data['medio_pago_id']]] : []);

        return array_map(function (array $pago) use ($usuario) {
            $medio = $this->mediosPago->paraCobrar($usuario, (int) $pago['medio_pago_id']);

            if ($medio->tipo === TipoPago::Credito) {
                throw ValidationException::withMessages(['medio_pago_id' => 'Elige con qué pagaste. Si la debes, ponla al crédito.']);
            }

            return ['medio' => $medio, 'monto' => isset($pago['monto']) ? round((float) $pago['monto'], 2) : null];
        }, array_values($pedidos));
    }

    /**
     * Cuánto se paga con cada método. Al contado deben sumar la compra; al
     * crédito, menos: la diferencia es la deuda.
     *
     * @param  array<int, array{medio: MedioPago, monto: float|null}>  $pagos
     * @return array<int, array{medio_pago_id: int, nombre: string, tipo: string, monto: float}>
     */
    private function repartir(array $pagos, float $total, bool $credito): array
    {
        $pagados = array_map(fn (array $p) => [
            'medio_pago_id' => $p['medio']->id,
            'nombre' => $p['medio']->nombre,
            'tipo' => $p['medio']->tipo->value,
            'monto' => $p['monto'] ?? $total,
        ], $pagos);

        if ($pagados === []) {
            return [];
        }

        $suma = round(array_sum(array_column($pagados, 'monto')), 2);

        if ($credito && $suma > $total - 0.009) {
            throw ValidationException::withMessages(['pagos' => 'Con lo que pagas ya cubres la compra: quita "Al crédito".']);
        }

        if (! $credito && abs($suma - $total) > 0.011) {
            throw ValidationException::withMessages([
                'pagos' => 'Los pagos suman S/ '.number_format($suma, 2).' y la compra es de S/ '.number_format($total, 2).'.',
            ]);
        }

        return $pagados;
    }

    /**
     * Las líneas de una compra que todavía no llega, como se guardan hasta recibirla.
     *
     * @param  array<int, array<string, mixed>>  $lineas
     * @param  array<int, ResultadoLinea>  $resultados  en el orden de las líneas
     * @return array<int, array<string, mixed>>
     */
    private function loQueFalta(array $lineas, array $resultados): array
    {
        ksort($lineas);

        return array_map(fn (array $linea, ResultadoLinea $r) => [
            'presentacion_id' => (int) $linea['presentacion_id'],
            'cantidad' => $r->cantidad,
            'costo_total' => $r->importe,
            'producto' => $r->producto->nombre,
            'presentacion' => $r->presentacion,
            'pedido' => $r->cantidad,
        ], array_values($lineas), $resultados);
    }

    /**
     * @param  array<int, ResultadoLinea>  $resultados
     * @return array<int, array<string, mixed>>
     */
    private function movimientos(User $usuario, array $resultados): array
    {
        return $this->procesador->movimientos($resultados, [
            'empresa_id' => $usuario->empresa_id,
            'usuario_id' => $usuario->id,
            'tipo' => TipoMovimiento::Compra,
            'fecha' => now(),
        ]);
    }

    /** @return array<int, ResultadoLinea> */
    private function calcular(array $lineas, bool $bloquear): array
    {
        return $this->procesador->procesar(
            $lineas,
            fn (array $linea, Producto $producto, ?Presentacion $presentacion) => $this->reglas->comprar(
                $producto,
                $presentacion,
                (float) $linea['cantidad'],
                isset($linea['costo_total'])
                    ? (float) $linea['costo_total']
                    : round((float) $linea['cantidad'] * (float) $linea['costo_unitario'], 2),
            ),
            $bloquear,
        );
    }

    /** @param array<int, ResultadoLinea> $resultados */
    private function total(array $resultados): float
    {
        return round(array_sum(array_map(fn (ResultadoLinea $r) => $r->importe, $resultados)), 2);
    }

    private function yaRegistrada(User $usuario, array $data): ?Compra
    {
        if (blank($data['referencia_externa'] ?? null)) {
            return null;
        }

        $existente = $this->compras->porReferencia($usuario->empresa_id, $data['referencia_externa']);

        return $existente ? $this->detalle($existente) : null;
    }
}
