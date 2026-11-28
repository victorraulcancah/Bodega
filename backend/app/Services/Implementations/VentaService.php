<?php

namespace App\Services\Implementations;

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
use App\Services\Interfaces\MedioPagoServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\VentaServiceInterface;
use App\Services\Inventario\ErrorInventario;
use App\Services\Inventario\ProcesadorLineas;
use App\Services\Inventario\ReglasInventario;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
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
        $resultados = $this->calcular($usuario, $data['lineas'], false);

        return [
            'lineas' => $resultados,
            'total' => $this->sumar($resultados, 'importe'),
            'ganancia' => $this->sumar($resultados, 'ganancia'),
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
                $resultados = $this->calcular($usuario, $data['lineas'], true);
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

            if ($venta->abonos()->exists()) {
                throw ValidationException::withMessages([
                    'venta' => 'Tiene cobros registrados: anúlalos primero en Cuentas por cobrar.',
                ]);
            }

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

    /**
     * Lo vendido vuelve al almacén, al costo que tenía al venderse.
     *
     * @return array<int, Producto>
     */
    private function devolverStock(User $usuario, Venta $venta, string $motivo): array
    {
        $lineas = $venta->lineas()->get();
        $productos = $this->productos->porIds($lineas->pluck('producto_id')->unique()->all(), true);

        $filas = $lineas->map(function (Movimiento $linea) use ($usuario, $productos, $motivo) {
            $producto = $productos->get($linea->producto_id);
            $costo = ($linea->importe - (float) $linea->ganancia) / $linea->unidades_base;
            $this->reglas->devolver($producto, $linea->unidades_base, $costo);

            return [
                ...$linea->only([
                    'empresa_id', 'producto_id', 'venta_id', 'producto_nombre', 'presentacion_nombre',
                    'codigo_sunat', 'tipo_igv', 'cantidad', 'unidades_base', 'importe', 'suelto',
                ]),
                'usuario_id' => $usuario->id,
                'tipo' => TipoMovimiento::AnulacionVenta,
                'fecha' => now(),
                'stock_resultante' => $producto->stock,
                'motivo' => $motivo,
            ];
        });

        foreach ($productos as $producto) {
            $this->productos->guardar($producto);
        }

        $this->productos->anotarMovimientos($filas->all());

        return $productos->values()->all();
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
    private function calcular(User $usuario, array $lineas, bool $bloquear): array
    {
        return $this->procesador->procesar(
            $lineas,
            fn (array $linea, Producto $producto, ?Presentacion $presentacion) => $presentacion === null
                ? $this->reglas->venderSuelto(
                    $producto,
                    ModoSuelto::from($linea['suelto']['modo']),
                    (float) $linea['suelto']['valor'],
                    (bool) ($linea['suelto']['redondear'] ?? true),
                )
                : $this->reglas->vender(
                    $producto,
                    $presentacion,
                    (float) $linea['cantidad'],
                    $this->precio($usuario, $presentacion, $linea['precio'] ?? null),
                ),
            $bloquear,
        );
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
    private function pago(User $usuario, array $data, float $total): array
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
        $contacto = $this->cliente($usuario, $data, $fiado);

        if ($fiado) {
            $cliente = $contacto?->nombre
                ?? throw ValidationException::withMessages(['cliente' => 'Escribe quién se lleva fiado.']);
        }

        return [
            'medio_pago_id' => $medio->id,
            'medio_pago_nombre' => $medio->nombre,
            'medio_pago_tipo' => $medio->tipo,
            'recibido' => $recibido,
            'vuelto' => $recibido === null ? 0.0 : round($recibido - $total, 2),
            'cliente' => $cliente,
            'cliente_id' => $contacto?->id,
        ];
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
