<?php

namespace App\Services\Implementations;

use App\Enums\EstadoSunat;
use App\Enums\ModoSuelto;
use App\Enums\TipoContacto;
use App\Enums\TipoMovimiento;
use App\Enums\TipoPago;
use App\Models\Contacto;
use App\Models\Movimiento;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\CajaRepositoryInterface;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use App\Repositories\Interfaces\VentaRepositoryInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\ComprobanteServiceInterface;
use App\Services\Interfaces\ContactoServiceInterface;
use App\Services\Interfaces\CreditoServiceInterface;
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\VentaServiceInterface;
use App\Services\Inventario\ErrorInventario;
use App\Services\Inventario\ProcesadorLineas;
use App\Services\Inventario\ReglasInventario;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class VentaService implements VentaServiceInterface
{
    public function __construct(
        private readonly VentaRepositoryInterface $ventas,
        private readonly ProcesadorLineas $procesador,
        private readonly ReglasInventario $reglas,
        private readonly NotificadorInterface $notificador,
        private readonly MedioPagoServiceInterface $mediosPago,
        private readonly CajaRepositoryInterface $cajas,
        private readonly ComprobanteServiceInterface $comprobantes,
        private readonly CajaServiceInterface $caja,
        private readonly ContactoServiceInterface $contactos,
        private readonly ProductoRepositoryInterface $productos,
        private readonly CreditoServiceInterface $credito,
    ) {}

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->ventas->paginar($filtros, $porPagina);
    }

    public function resumen(array $filtros): array
    {
        return $this->ventas->resumen($filtros);
    }

    public function detalle(Venta $venta): Venta
    {
        return $this->ventas->cargarDetalle($venta);
    }

    public function cotizar(User $usuario, array $data): array
    {
        $resultados = $this->calcular($usuario, $data['lineas'], false, null, $data['descuento'] ?? null);
        $this->exigirCobro($resultados);

        return [
            'lineas' => $resultados,
            'total' => $this->sumar($resultados, 'importe'),
            'ganancia' => $this->sumar($resultados, 'ganancia'),
            ...$this->rebajas($resultados),
        ];
    }

    public function registrar(User $usuario, array $data): Venta
    {
        // Si la app reintenta, se devuelve la venta ya cobrada.
        if ($existente = $this->yaRegistrada($usuario, $data)) {
            return $existente;
        }

        // Sin comprobante queda como nota de venta.
        $pedido = $data['comprobante'] ?? null;

        if ($pedido !== null && ! $usuario->puede('comprobantes.emitir')) {
            throw ValidationException::withMessages(['comprobante' => 'No tienes permiso para emitir boletas ni facturas.']);
        }

        try {
            [$venta, $productos, $comprobante] = DB::transaction(function () use ($usuario, $data, $pedido) {
                $resultados = $this->calcular($usuario, $data['lineas'], true, null, $data['descuento'] ?? null);
                $this->exigirCobro($resultados);
                $total = $this->sumar($resultados, 'importe');
                // El pago se revisa antes de guardar: si no alcanza, no cambia nada.
                $pago = $this->pago($usuario, $data, $total);
                $productos = $this->procesador->guardarStock($resultados);
                $fecha = now();

                // Toma el turno de la bodega antes de mirar la caja.
                $numero = $this->ventas->siguienteNumero($usuario->empresa_id);

                $venta = $this->ventas->crear([
                    ...$pago,
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    // Con la caja cerrada se vende igual, sin turno.
                    'caja_id' => $this->cajas->abierta($usuario->empresa_id, true)?->id,
                    'numero' => $numero,
                    'fecha' => $fecha,
                    'total' => $total,
                    'ganancia' => $this->sumar($resultados, 'ganancia'),
                    'referencia_externa' => $data['referencia_externa'] ?? null,
                ], $this->procesador->movimientos($resultados, [
                    'empresa_id' => $usuario->empresa_id,
                    'usuario_id' => $usuario->id,
                    'tipo' => TipoMovimiento::Venta,
                    'fecha' => $fecha,
                ]));

                if ($venta->medio_pago_tipo === TipoPago::Credito) {
                    $this->credito->exigirLinea($venta->cliente_id);
                    $this->credito->aplicar($usuario, $venta->cliente_id);
                }

                // Si no se puede emitir, la venta tampoco se guarda.
                $comprobante = $pedido === null ? null
                    : $this->comprobantes->registrarDeVenta($usuario, $venta, $pedido);

                return [$venta, $productos, $comprobante];
            }, 3);
        } catch (UniqueConstraintViolationException $e) {
            // Dos reintentos a la vez con la misma referencia: gana el primero.
            return $this->yaRegistrada($usuario, $data) ?? throw $e;
        }

        $this->notificador->stockActualizado($usuario->empresa_id, $productos);

        // SUNAT se llama con todo guardado, sin mantener bloqueos abiertos.
        if ($comprobante !== null) {
            $this->comprobantes->intentarEnvio($comprobante);
        }

        return $this->detalle($venta);
    }

    public function anular(User $usuario, Venta $venta, string $motivo): Venta
    {
        [$nota, $productos] = DB::transaction(function () use ($usuario, $venta, $motivo) {
            $venta = $this->ventas->bloquear($venta);

            if ($venta->anulada_el !== null) {
                return [$this->comprobantes->registrarAnulacion($usuario, $venta, $motivo), []];
            }

            // Ya se cobró algo de lo fiado. Lo tomado de un anticipo vuelve solo.
            if ($venta->abonos()->where('de_anticipo', false)->exists()) {
                throw ValidationException::withMessages([
                    'venta' => 'Tiene cobros registrados: anúlalos primero en Cuentas por cobrar.',
                ]);
            }

            $this->credito->liberar($usuario, $venta);

            // Mismo orden de reservas que al vender: productos y luego caja.
            $productos = $this->devolverStock($usuario, $venta, $motivo);
            $caja = $this->caja->devolverVenta($usuario, $venta);
            $nota = $this->comprobantes->registrarAnulacion($usuario, $venta, $motivo);

            $this->ventas->actualizar($venta, [
                ...$caja,
                'anulada_el' => now(),
                'anulada_por' => $usuario->id,
                'motivo_anulacion' => $motivo,
            ]);

            if ($venta->medio_pago_tipo === TipoPago::Credito && $venta->cliente_id !== null) {
                $this->credito->aplicar($usuario, $venta->cliente_id);
            }

            return [$nota, $productos];
        }, 3);

        if ($nota?->wasRecentlyCreated) {
            $this->comprobantes->intentarEnvio($nota);
        }

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($venta->refresh());
    }

    public function cotizarCorreccion(User $usuario, Venta $venta, array $data): array
    {
        $this->exigirCorregible($venta);
        $plan = $this->correccion($usuario, $venta, $data['lineas'], false);
        $this->exigirCobro($plan['lineas']);

        return [
            'lineas' => $plan['lineas'],
            'total' => $this->sumar($plan['lineas'], 'importe'),
            'ganancia' => $this->sumar($plan['lineas'], 'ganancia'),
            ...$this->rebajas($plan['lineas']),
            'del_turno' => $this->caja->esDelTurno($usuario, $venta),
        ];
    }

    public function editar(User $usuario, Venta $venta, array $data): Venta
    {
        $productos = DB::transaction(function () use ($usuario, $venta, $data) {
            $venta = $this->ventas->bloquear($venta);
            $referencia = $data['referencia_externa'] ?? null;

            // Un reintento de la app no corrige dos veces.
            if (filled($referencia) && $this->ventas->yaCambiada($venta, $referencia)) {
                return [];
            }

            $this->exigirCorregible($venta);
            $plan = $this->correccion($usuario, $venta, $data['lineas'], true);
            $this->exigirCobro($plan['lineas']);
            $total = $this->sumar($plan['lineas'], 'importe');
            $pago = $this->pago($usuario, $data, $total, $venta);
            $this->exigirCobrosCompatibles($venta, $pago, $total);

            if ($plan['quitadas'] === [] && $plan['nuevas'] === [] && $this->mismoPago($venta, $pago)) {
                return [];
            }

            // La caja va antes de cambiar la venta: así conserva lo que tenía.
            $this->caja->corregirVenta(
                $usuario,
                $venta,
                $pago['medio_pago_tipo'] === TipoPago::Efectivo ? $total : 0.0,
                (bool) ($data['mover_caja'] ?? true),
            );
            $antes = $this->foto($venta);
            $ahora = now();
            // Si debe más que antes, hay que volver a mirar su línea.
            $debeMas = $venta->medio_pago_tipo !== TipoPago::Credito
                || $venta->cliente_id !== $pago['cliente_id'] || $total > $venta->total + 0.001;
            $this->credito->liberar($usuario, $venta);
            $anterior = $venta->medio_pago_tipo === TipoPago::Credito ? $venta->cliente_id : null;

            foreach ($plan['productos'] as $producto) {
                $this->productos->guardar($producto);
            }

            $this->ventas->reemplazarLineas($venta, $plan['quitadas']);
            $this->productos->anotarMovimientos($plan['vueltas']);
            $this->ventas->agregarLineas($venta, $this->procesador->movimientos($plan['nuevas'], [
                'empresa_id' => $usuario->empresa_id,
                'usuario_id' => $usuario->id,
                'tipo' => TipoMovimiento::Venta,
                'fecha' => $ahora,
            ]));
            $this->ventas->actualizar($venta, [
                ...$pago,
                'total' => $total,
                'ganancia' => $this->sumar($plan['lineas'], 'ganancia'),
            ]);
            $this->ventas->anotarCambio($venta, [
                'empresa_id' => $usuario->empresa_id,
                'usuario_id' => $usuario->id,
                'antes' => $antes,
                'referencia_externa' => $referencia,
                'fecha' => $ahora,
            ]);

            if ($pago['medio_pago_tipo'] === TipoPago::Credito) {
                if ($debeMas) {
                    $this->credito->exigirLinea($pago['cliente_id']);
                }
                $this->credito->aplicar($usuario, $pago['cliente_id']);
            }

            // Si la venta cambió de dueño, lo suyo paga lo demás que deba.
            if ($anterior !== null && $anterior !== $pago['cliente_id']) {
                $this->credito->aplicar($usuario, $anterior);
            }

            return $plan['productos'];
        }, 3);

        if ($productos !== []) {
            $this->notificador->stockActualizado($usuario->empresa_id, $productos);
        }

        return $this->detalle($venta->refresh());
    }

    /**
     * Arma cómo quedaría la venta. Las líneas que siguen igual no se tocan; las
     * quitadas o cambiadas vuelven al stock y las cambiadas y nuevas salen.
     *
     * @return array{
     *     lineas: array<int, ResultadoLinea>,
     *     nuevas: array<int, ResultadoLinea>,
     *     quitadas: array<int, int>,
     *     vueltas: array<int, array<string, mixed>>,
     *     productos: array<int, Producto>
     * }
     */
    private function correccion(User $usuario, Venta $venta, array $lineas, bool $bloquear): array
    {
        ksort($lineas);
        $lineas = array_values($lineas);
        $actuales = $venta->lineas()->get()->keyBy('id');
        $iguales = [];
        $cambiadas = [];
        $nuevas = [];

        foreach ($lineas as $i => $linea) {
            if (! isset($linea['linea_id'])) {
                $nuevas[$i] = $linea;

                continue;
            }

            $id = (int) $linea['linea_id'];
            $original = $actuales->pull($id)
                ?? $this->fallar("lineas.{$i}", 'Esa venta cambió: ciérrala y vuelve a abrirla.');
            $cobrado = $original->importe / $original->cantidad;
            $cantidad = (float) ($linea['cantidad'] ?? $original->cantidad);
            $precio = isset($linea['precio']) ? (float) $linea['precio'] : $cobrado;

            if (abs($cantidad - $original->cantidad) < 0.0005 && abs($precio - $cobrado) < 0.001) {
                $iguales[$i] = $original;
            } elseif ($original->suelto) {
                $this->fallar("lineas.{$i}", 'Lo suelto no se cambia: quítalo y vuelve a pesarlo.');
            } else {
                $cambiadas[$i] = [$original, $cantidad, $precio];
            }
        }

        // Vuelve todo lo que ya no queda igual: lo quitado y lo cambiado.
        $vuelven = collect($cambiadas)->map(fn (array $c) => $c[0])->values()->concat($actuales->values());
        $productos = $this->productos->porIds(
            $vuelven->concat($iguales)->pluck('producto_id')->unique()->values()->all(),
            $bloquear,
        );
        $vueltas = $this->devolver($usuario, $vuelven, $productos, TipoMovimiento::CorreccionVenta, 'Venta corregida');
        $resultados = [];

        foreach ($cambiadas as $i => [$original, $cantidad, $precio]) {
            $producto = $productos->get($original->producto_id);
            $this->exigirPrecio($usuario, $producto, $original, $precio);

            try {
                $resultados[$i] = $this->reglas->recontar($producto, $original, $cantidad, $precio);
            } catch (ErrorInventario $e) {
                $this->fallar("lineas.{$i}", "{$producto->nombre}: {$e->getMessage()}");
            }
        }

        if ($nuevas !== []) {
            $calculadas = $this->calcular($usuario, $nuevas, $bloquear, $productos);
            $resultados += array_combine(array_keys($nuevas), $calculadas);
        }

        ksort($resultados);
        $salen = $resultados;

        foreach ($iguales as $i => $original) {
            $resultados[$i] = $this->comoEstaba($productos->get($original->producto_id), $original);
        }

        ksort($resultados);
        $tocados = collect($salen)->map(fn (ResultadoLinea $r) => $r->producto)
            ->concat($vuelven->map(fn (Movimiento $l) => $productos->get($l->producto_id)))
            ->unique('id')->values()->all();

        return [
            'lineas' => array_values($resultados),
            'nuevas' => array_values($salen),
            'quitadas' => $vuelven->pluck('id')->all(),
            'vueltas' => $vueltas,
            'productos' => $tocados,
        ];
    }

    /** Una línea que no cambia, tal como se cobró. */
    private function comoEstaba(Producto $producto, Movimiento $linea): ResultadoLinea
    {
        return new ResultadoLinea(
            producto: $producto,
            presentacion: $linea->presentacion_nombre,
            cantidad: $linea->cantidad,
            unidadesBase: $linea->unidades_base,
            importe: $linea->importe,
            stockResultante: $producto->stock,
            costoPromedio: $producto->costo_promedio,
            ganancia: $linea->ganancia,
            suelto: $linea->suelto,
            descuento: $linea->descuento,
            regalo: $linea->regalo,
        );
    }

    private function exigirCorregible(Venta $venta): void
    {
        if ($venta->anulada_el !== null) {
            $this->fallar('venta', 'La venta está anulada.');
        }

        // Una rechazada por SUNAT no vale: esa venta sigue siendo nota de venta.
        $comprobante = $venta->comprobantes()->where('estado', '!=', EstadoSunat::Rechazado->value)->first();

        if ($comprobante !== null) {
            $this->fallar('venta', "Tiene {$comprobante->numeroCompleto()}: una boleta o factura no se cambia. Anúlala y vuelve a cobrar.");
        }
    }

    /** @param  array<string, mixed>  $pago */
    private function exigirCobrosCompatibles(Venta $venta, array $pago, float $total): void
    {
        $cobrado = round($venta->abonos()->where('de_anticipo', false)->sum('monto'), 2);

        if ($cobrado <= 0) {
            return;
        }

        if ($pago['medio_pago_tipo'] !== TipoPago::Credito || $pago['cliente_id'] !== $venta->cliente_id
            || $total < $cobrado - 0.001) {
            $this->fallar('venta', 'Ya se cobraron S/ '.number_format($cobrado, 2).' de esta venta: debe seguir fiada '
                .'al mismo cliente y no bajar de ese monto. Corrige primero los cobros en Cuentas por cobrar.');
        }
    }

    private function exigirPrecio(User $usuario, Producto $producto, Movimiento $linea, float $precio): void
    {
        $cobrado = $linea->importe / $linea->cantidad;
        $deLista = $producto->presentaciones->firstWhere('id', $linea->presentacion_id)?->precio_venta;

        // Dejar el cobrado o volver al de lista lo puede cualquiera que corrija.
        $permitido = abs($precio - $cobrado) < 0.001
            || ($deLista !== null && abs($precio - $deLista) < 0.001);

        if (! $permitido && ! $usuario->puede('ventas.rebajar')) {
            $this->fallar('precio', 'No tienes permiso para cambiar el precio.');
        }
    }

    /** @param  array<string, mixed>  $pago */
    private function mismoPago(Venta $venta, array $pago): bool
    {
        return $venta->medio_pago_id === $pago['medio_pago_id']
            && $venta->cliente_id === $pago['cliente_id']
            && $venta->cliente === $pago['cliente']
            && abs((float) $venta->recibido - (float) $pago['recibido']) < 0.001;
    }

    /**
     * Cómo estaba la venta antes de corregirla.
     *
     * @return array<string, mixed>
     */
    private function foto(Venta $venta): array
    {
        return [
            'total' => $venta->total,
            'medio_pago' => $venta->medio_pago_nombre,
            'cliente' => $venta->cliente,
            'lineas' => $venta->lineas()->get()->map(fn (Movimiento $l) => $l->only([
                'producto_nombre', 'presentacion_nombre', 'cantidad', 'importe',
            ]))->all(),
        ];
    }

    /**
     * Lo vendido vuelve al almacén, al costo que tenía al venderse.
     *
     * @return array<int, Producto>
     */
    private function devolverStock(User $usuario, Venta $venta, string $motivo): array
    {
        $lineas = $venta->lineas()->get();
        $productos = $this->productos->porIds($lineas->pluck('producto_id')->unique()->all(), true);
        $filas = $this->devolver($usuario, $lineas, $productos, TipoMovimiento::AnulacionVenta, $motivo);

        foreach ($productos as $producto) {
            $this->productos->guardar($producto);
        }

        $this->productos->anotarMovimientos($filas);

        return $productos->values()->all();
    }

    /**
     * Repone el stock en memoria y arma las filas del kardex.
     *
     * @param  Collection<int, Movimiento>  $lineas
     * @param  Collection<int, Producto>  $productos  por id
     * @return array<int, array<string, mixed>>
     */
    private function devolver(
        User $usuario,
        Collection $lineas,
        Collection $productos,
        TipoMovimiento $tipo,
        string $motivo,
    ): array {
        return $lineas->map(function (Movimiento $linea) use ($usuario, $productos, $tipo, $motivo) {
            $producto = $productos->get($linea->producto_id);
            $this->reglas->devolver($producto, $linea->unidades_base, $this->reglas->costoVendido($linea));

            return [
                ...$linea->only([
                    'empresa_id', 'producto_id', 'presentacion_id', 'venta_id', 'producto_nombre',
                    'presentacion_nombre', 'codigo_sunat', 'tipo_igv', 'cantidad', 'unidades_base', 'importe', 'suelto',
                ]),
                'usuario_id' => $usuario->id,
                'tipo' => $tipo,
                'fecha' => now(),
                'stock_resultante' => $producto->stock,
                'motivo' => $motivo,
            ];
        })->values()->all();
    }

    /**
     * A quién queda anotada la venta: el elegido, quien se llevó fiado o el
     * cliente del comprobante.
     */
    private function cliente(User $usuario, array $data, bool $fiado): ?Contacto
    {
        if (isset($data['cliente_id'])) {
            return $this->contactos->exigir(TipoContacto::Cliente, (int) $data['cliente_id'], 'cliente_id');
        }

        $comprobante = $data['comprobante']['cliente'] ?? [];
        $nombre = trim((string) ($data['cliente'] ?? $comprobante['nombre'] ?? ''));
        $documento = $comprobante['num_doc'] ?? null;

        if ($nombre === '' || (! $fiado && blank($documento))) {
            return null;
        }

        return $this->contactos->reconocer(
            $usuario,
            TipoContacto::Cliente,
            $nombre,
            $documento,
            $comprobante['direccion'] ?? null,
        );
    }

    /** @return array<int, ResultadoLinea> */
    private function calcular(
        User $usuario,
        array $lineas,
        bool $bloquear,
        ?Collection $productos = null,
        ?array $global = null,
    ): array {
        $resultados = $this->procesador->procesar(
            $lineas,
            function (array $linea, Producto $producto, ?Presentacion $presentacion) use ($usuario) {
                [$descuento, $regalo] = $this->rebajaDe($usuario, $linea);

                return $presentacion === null
                    ? $this->reglas->venderSuelto(
                        $producto,
                        ModoSuelto::from($linea['suelto']['modo']),
                        (float) $linea['suelto']['valor'],
                        (bool) ($linea['suelto']['redondear'] ?? true),
                        $descuento,
                        $regalo,
                    )
                    : $this->reglas->vender(
                        $producto,
                        $presentacion,
                        (float) $linea['cantidad'],
                        $this->precio($usuario, $presentacion, $linea['precio'] ?? null),
                        $descuento,
                        $regalo,
                    );
            },
            $bloquear,
            $productos,
        );

        return $global === null ? $resultados : $this->repartir($usuario, $resultados, $global);
    }

    /**
     * El descuento y el regalo que pide una línea; hace falta permiso.
     *
     * @return array{?array<string, mixed>, bool}
     */
    private function rebajaDe(User $usuario, array $linea): array
    {
        $descuento = $linea['descuento'] ?? null;
        $regalo = (bool) ($linea['regalo'] ?? false);

        if (($descuento !== null || $regalo) && ! $usuario->puede('ventas.descontar')) {
            throw new ErrorInventario('No tienes permiso para dar descuentos ni regalos.');
        }

        return [$descuento, $regalo];
    }

    /**
     * Un descuento a toda la venta: se reparte entre lo que se cobra, en
     * proporción a lo que vale cada línea, para que cada una lleve su parte.
     *
     * @param  array<int, ResultadoLinea>  $resultados
     * @param  array{tipo: string, valor: float|int|string}  $global
     * @return array<int, ResultadoLinea>
     */
    private function repartir(User $usuario, array $resultados, array $global): array
    {
        if (! $usuario->puede('ventas.descontar')) {
            $this->fallar('descuento', 'No tienes permiso para dar descuentos ni regalos.');
        }

        $cobradas = array_keys(array_filter($resultados, fn (ResultadoLinea $r) => ! $r->regalo));
        $base = round(array_sum(array_map(fn (int $i) => $resultados[$i]->importe, $cobradas)), 2);

        try {
            $descuento = $this->reglas->rebaja($base, $global);
        } catch (ErrorInventario $e) {
            $this->fallar('descuento', $e->getMessage());
        }

        $resto = $descuento;

        foreach ($cobradas as $posicion => $i) {
            $ultima = $posicion === array_key_last($cobradas);
            $parte = $ultima
                ? $resto
                : round($descuento * $resultados[$i]->importe / $base, 2);
            // Ninguna línea queda en cero por el reparto.
            $parte = min($parte, round($resultados[$i]->importe - 0.01, 2));
            $resto = round($resto - $parte, 2);

            $resultados[$i] = $resultados[$i]->conDescuentoExtra($parte);
        }

        return $resultados;
    }

    /** Que quede algo por cobrar: no todo puede ser regalo. */
    private function exigirCobro(array $resultados): void
    {
        if ($this->sumar($resultados, 'importe') <= 0) {
            $this->fallar('lineas', 'Debe haber algo que cobrar: no todo puede ser regalo.');
        }
    }

    /**
     * Cuánto se rebajó y cuánto se regaló, para mostrarlo junto al total.
     *
     * @param  array<int, ResultadoLinea>  $resultados
     * @return array{subtotal: float, descuento: float, regalos: float}
     */
    private function rebajas(array $resultados): array
    {
        $cobradas = array_filter($resultados, fn (ResultadoLinea $r) => ! $r->regalo);
        $descuento = round(array_sum(array_map(fn (ResultadoLinea $r) => $r->descuento, $cobradas)), 2);
        $regalos = round(array_sum(array_map(
            fn (ResultadoLinea $r) => $r->regalo ? $r->descuento : 0,
            $resultados,
        )), 2);

        return [
            'subtotal' => round($this->sumar($cobradas, 'importe') + $descuento, 2),
            'descuento' => $descuento,
            'regalos' => $regalos,
        ];
    }

    /** Cobrar otro precio que el de la presentación necesita permiso. */
    private function precio(User $usuario, Presentacion $presentacion, mixed $pedido): ?float
    {
        if ($pedido === null) {
            return null;
        }

        if (abs((float) $pedido - $presentacion->precio_venta) > 0.001 && ! $usuario->puede('ventas.rebajar')) {
            throw new ErrorInventario('No tienes permiso para cambiar el precio.');
        }

        return (float) $pedido;
    }

    /**
     * Revisa que el pago cubra el total y arma lo que se guarda de él.
     *
     * @return array<string, mixed>
     */
    private function pago(User $usuario, array $data, float $total, ?Venta $anterior = null): array
    {
        $medio = $this->mediosPago->paraCobrar($usuario, (int) $data['medio_pago_id']);
        $recibido = null;
        $cliente = null;

        if ($medio->tipo === TipoPago::Efectivo) {
            $recibido = round((float) ($data['recibido'] ?? 0), 2);

            if ($recibido < $total - 0.001) {
                throw ValidationException::withMessages([
                    'recibido' => 'Faltan S/ '.number_format($total - $recibido, 2).'.',
                ]);
            }
        }

        $fiado = $medio->tipo === TipoPago::Credito;
        // Al corregir sin tocar al cliente, sigue el que estaba.
        $seguir = $anterior?->cliente_id !== null && ! isset($data['cliente_id'])
            && blank($data['cliente'] ?? null);
        $contacto = $seguir ? null : $this->cliente($usuario, $data, $fiado);
        $nombre = $seguir ? $anterior->cliente : $contacto?->nombre;

        if ($fiado) {
            $cliente = $nombre
                ?? throw ValidationException::withMessages(['cliente' => 'Escribe quién se lleva fiado.']);
        }

        return [
            'medio_pago_id' => $medio->id,
            'medio_pago_nombre' => $medio->nombre,
            'medio_pago_tipo' => $medio->tipo,
            'recibido' => $recibido,
            'vuelto' => $recibido === null ? 0.0 : round($recibido - $total, 2),
            'cliente' => $cliente,
            'cliente_id' => $seguir ? $anterior->cliente_id : $contacto?->id,
        ];
    }

    private function fallar(string $campo, string $mensaje): never
    {
        throw ValidationException::withMessages([$campo => $mensaje]);
    }

    /** @param array<int, ResultadoLinea> $resultados */
    private function sumar(array $resultados, string $campo): float
    {
        return round(array_sum(array_map(fn (ResultadoLinea $r) => (float) $r->{$campo}, $resultados)), 2);
    }

    private function yaRegistrada(User $usuario, array $data): ?Venta
    {
        if (blank($data['referencia_externa'] ?? null)) {
            return null;
        }

        $existente = $this->ventas->porReferencia($usuario->empresa_id, $data['referencia_externa']);

        return $existente ? $this->detalle($existente) : null;
    }
}
