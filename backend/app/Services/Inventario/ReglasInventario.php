<?php

namespace App\Services\Inventario;

use App\Enums\ModoSuelto;
use App\Models\Movimiento;
use App\Models\Presentacion;
use App\Models\Producto;

/**
 * Las reglas de stock, costo y precio. No guardan nada: cambian el stock y el
 * costo del producto en memoria y devuelven lo que pasó.
 */
class ReglasInventario
{
    /** Margen para comparar cantidades con decimales. */
    private const TOLERANCIA = 0.0005;

    /**
     * Entra mercadería: el stock sube en unidades base y el costo pasa a ser el
     * promedio ponderado entre lo que había y lo que llega.
     */
    public function comprar(Producto $producto, Presentacion $presentacion, float $cantidad, float $total): ResultadoLinea
    {
        if ($presentacion->factor < 1 - self::TOLERANCIA) {
            throw new ErrorInventario("\"{$presentacion->nombre}\" es solo para vender.");
        }

        $this->validarCantidad($producto, $presentacion, $cantidad);

        if ($total <= 0) {
            throw new ErrorInventario('Escribe cuánto pagaste.');
        }

        $entran = round($cantidad * $presentacion->factor, 3);
        $stock = round($producto->stock + $entran, 3);
        $valorAnterior = $producto->stock * $producto->costo_promedio;

        $producto->costo_promedio = round(($valorAnterior + $total) / $stock, 6);
        $producto->stock = $stock;

        return new ResultadoLinea(
            producto: $producto,
            presentacion: $presentacion->nombre,
            cantidad: $cantidad,
            unidadesBase: $entran,
            importe: round($total, 2),
            stockResultante: $stock,
            costoPromedio: $producto->costo_promedio,
            unidadSunat: $presentacion->codigo_sunat,
        );
    }

    /**
     * Venta de empaques o unidades. Sin precio usa el de la presentación.
     *
     * @param  array{tipo: string, valor: float|int|string}|null  $descuento  se rebaja de lo que vale la línea
     * @param  bool  $regalo  se entrega sin cobrar
     */
    public function vender(
        Producto $producto,
        Presentacion $presentacion,
        float $cantidad,
        ?float $precio = null,
        ?array $descuento = null,
        bool $regalo = false,
    ): ResultadoLinea {
        if (! $presentacion->se_vende) {
            throw new ErrorInventario("\"{$presentacion->nombre}\" no se vende.");
        }

        $this->validarCantidad($producto, $presentacion, $cantidad);

        $precio ??= $presentacion->precio_venta;

        if ($precio <= 0) {
            throw new ErrorInventario('Falta el precio de venta.');
        }

        [$importe, $rebaja] = $this->descontar(round($cantidad * $precio, 2), $descuento, $regalo);

        return $this->sacar(
            $producto,
            $presentacion->nombre,
            $cantidad,
            round($cantidad * $presentacion->factor, 3),
            $importe,
            unidadSunat: $presentacion->codigo_sunat,
            presentacionId: $presentacion->id,
            descuento: $rebaja,
            regalo: $regalo,
        );
    }

    /**
     * Venta pesada o medida al momento. [$valor] son kilos, gramos o soles según
     * el modo; el servidor calcula cuánto sale y cuánto se cobra.
     */
    public function venderSuelto(
        Producto $producto,
        ModoSuelto $modo,
        float $valor,
        bool $redondear = true,
        ?array $descuento = null,
        bool $regalo = false,
    ): ResultadoLinea {
        $suelta = $this->presentacionSuelta($producto)
            ?? throw new ErrorInventario('Este producto no se vende suelto.');

        [$unidades, $importe, $regla] = match ($modo) {
            ModoSuelto::Medida => [$valor, ...$this->cobrar($producto, $suelta, $valor, $redondear)],
            ModoSuelto::Chica => $this->porMedidaChica($producto, $suelta, $valor, $redondear),
            ModoSuelto::Monto => $this->porMonto($producto, $suelta, $valor),
        };

        $unidades = round($unidades, 3);

        if ($unidades <= 0) {
            throw new ErrorInventario('Escribe una cantidad mayor que cero.');
        }

        if ($importe <= 0) {
            throw new ErrorInventario('Sale en S/ 0.00: vende un poco más.');
        }

        [$cobrado, $rebaja] = $this->descontar(round($importe, 2), $descuento, $regalo);

        return $this->sacar(
            $producto,
            $suelta->nombre,
            $unidades,
            $unidades,
            $cobrado,
            suelto: true,
            regla: $regla,
            // Lo suelto se declara en la unidad que se pesó o midió.
            unidadSunat: $producto->unidad_base->codigoSunat(),
            presentacionId: $suelta->id,
            descuento: $rebaja,
            regalo: $regalo,
        );
    }

    /**
     * Cuánto se cobra y cuánto se rebaja de lo que vale una línea. Un regalo no
     * se cobra: lo rebajado es todo su valor.
     *
     * @param  array{tipo: string, valor: float|int|string}|null  $descuento
     * @return array{float, float} importe y descuento
     */
    public function descontar(float $valor, ?array $descuento, bool $regalo = false): array
    {
        if ($regalo) {
            if ($descuento !== null) {
                throw new ErrorInventario('Un regalo no lleva descuento.');
            }

            return [0.0, $valor];
        }

        if ($descuento === null) {
            return [$valor, 0.0];
        }

        $rebaja = $this->rebaja($valor, $descuento);

        return [round($valor - $rebaja, 2), $rebaja];
    }

    /**
     * Cuánto es el descuento sobre un valor: un monto o un porcentaje. No puede
     * llegar a todo el valor (eso es un regalo).
     *
     * @param  array{tipo: string, valor: float|int|string}  $descuento
     */
    public function rebaja(float $valor, array $descuento): float
    {
        $pedido = (float) $descuento['valor'];

        if ($descuento['tipo'] === 'porcentaje') {
            if ($pedido <= 0 || $pedido >= 100) {
                throw new ErrorInventario('El porcentaje va de 0 a 100 sin llegar a 100: para no cobrar usa regalo.');
            }

            $rebaja = round($valor * $pedido / 100, 2);
        } else {
            $rebaja = round($pedido, 2);
        }

        if ($rebaja <= 0 || $rebaja >= $valor - 0.001) {
            throw new ErrorInventario('El descuento debe ser menor que lo que vale (S/ '.number_format($valor, 2).').');
        }

        return $rebaja;
    }

    /**
     * Corrige cuántas se llevó de una línea ya vendida: mantiene el precio que
     * se cobró (o el nuevo que se indique) y el costo de aquella venta. La línea
     * anterior ya debe haber vuelto al stock con [devolver].
     */
    public function recontar(
        Producto $producto,
        Movimiento $linea,
        float $cantidad,
        float $precio,
    ): ResultadoLinea {
        $factor = $linea->unidades_base / $linea->cantidad;
        // Solo lo suelto a granel admite decimales; empaques y unidades van enteros.
        $admiteDecimales = $producto->unidad_base->fraccionable() && abs($factor - 1) < self::TOLERANCIA;

        if ($cantidad <= 0) {
            throw new ErrorInventario('Escribe una cantidad mayor que cero.');
        }

        if (! $admiteDecimales && abs($cantidad - round($cantidad)) > self::TOLERANCIA / 10) {
            throw new ErrorInventario("\"{$linea->presentacion_nombre}\" se cuenta en números enteros.");
        }

        $unidades = round($cantidad * $factor, 3);
        $costo = $this->costoVendido($linea);
        $valor = $producto->stock * $producto->costo_promedio - $unidades * $costo;

        $resultado = $this->sacar(
            $producto,
            $linea->presentacion_nombre,
            $cantidad,
            $unidades,
            round($cantidad * $precio, 2),
            unidadSunat: $linea->codigo_sunat ?? 'NIU',
            presentacionId: $linea->presentacion_id,
            costo: $costo,
            tipoIgv: $linea->tipo_igv,
            // Lo rebajado o regalado sigue en la misma proporción.
            descuento: round($cantidad * $linea->descuento / $linea->cantidad, 2),
            regalo: $linea->regalo,
        );

        // Sale al costo con el que había vuelto: el promedio queda como estaba.
        if ($producto->stock > 0 && $valor > 0) {
            $producto->costo_promedio = round($valor / $producto->stock, 6);
        }

        return $resultado;
    }

    /** Lo que costó cada unidad base de una línea vendida. */
    public function costoVendido(Movimiento $linea): float
    {
        return max(0, ($linea->importe - (float) $linea->ganancia) / $linea->unidades_base);
    }

    /**
     * Vuelve al stock lo de una venta anulada, al costo que tenía entonces.
     */
    public function devolver(Producto $producto, float $unidades, float $costoUnitario): void
    {
        $stock = round($producto->stock + $unidades, 3);
        $valor = $producto->stock * $producto->costo_promedio + $unidades * max(0, $costoUnitario);

        $producto->costo_promedio = round($valor / $stock, 6);
        $producto->stock = $stock;
    }

    /**
     * Saca del stock lo de una compra anulada y quita su valor del promedio.
     */
    public function retirar(Producto $producto, float $unidades, float $pagado): void
    {
        if ($unidades > $producto->stock + self::TOLERANCIA) {
            throw new ErrorInventario('Ya salió parte de lo comprado: no alcanza el stock para anularlo.');
        }

        $stock = round($producto->stock - $unidades, 3);

        if ($stock < self::TOLERANCIA) {
            $producto->stock = 0.0;

            return;
        }

        $valor = $producto->stock * $producto->costo_promedio - $pagado;

        // Si las cuentas no dan (hubo ventas de por medio), se queda el promedio.
        if ($valor > 0) {
            $producto->costo_promedio = round($valor / $stock, 6);
        }

        $producto->stock = $stock;
    }

    /** La presentación con la que se vende suelto (el precio por kilo), si la hay. */
    public function presentacionSuelta(Producto $producto): ?Presentacion
    {
        if (! $producto->unidad_base->fraccionable()) {
            return null;
        }

        return $producto->presentaciones->first(
            fn (Presentacion $p) => $p->esBase() && $p->se_vende && $p->precio_venta > 0,
        );
    }

    private function validarCantidad(Producto $producto, Presentacion $presentacion, float $cantidad): void
    {
        if ($cantidad <= 0) {
            throw new ErrorInventario('Escribe una cantidad mayor que cero.');
        }

        // Solo lo suelto a granel admite decimales; empaques y unidades van enteros.
        $admiteDecimales = $producto->unidad_base->fraccionable() && $presentacion->esBase();

        if (! $admiteDecimales && abs($cantidad - round($cantidad)) > self::TOLERANCIA / 10) {
            throw new ErrorInventario("\"{$presentacion->nombre}\" se cuenta en números enteros.");
        }
    }

    private function sacar(
        Producto $producto,
        string $presentacion,
        float $cantidad,
        float $salen,
        float $importe,
        bool $suelto = false,
        ?string $regla = null,
        string $unidadSunat = 'NIU',
        ?int $presentacionId = null,
        ?float $costo = null,
        ?string $tipoIgv = null,
        float $descuento = 0,
        bool $regalo = false,
    ): ResultadoLinea {
        if ($salen > $producto->stock + self::TOLERANCIA) {
            $simbolo = $producto->unidad_base->simbolo();

            throw new ErrorInventario(
                'No alcanza el stock: hay '.$this->texto($producto->stock)." {$simbolo} y se necesitan ".$this->texto($salen).'.',
            );
        }

        $resto = round($producto->stock - $salen, 3);
        $producto->stock = $resto < self::TOLERANCIA ? 0.0 : $resto;

        return new ResultadoLinea(
            producto: $producto,
            presentacion: $presentacion,
            cantidad: $cantidad,
            unidadesBase: $salen,
            importe: $importe,
            stockResultante: $producto->stock,
            costoPromedio: $producto->costo_promedio,
            ganancia: round($importe - $salen * ($costo ?? $producto->costo_promedio), 2),
            suelto: $suelto,
            regla: $regla,
            unidadSunat: $unidadSunat,
            presentacionId: $presentacionId,
            tipoIgv: $tipoIgv,
            descuento: $descuento,
            regalo: $regalo,
        );
    }

    /**
     * Precio propio de la fracción (¼ kg, ½ kg) o, si no lo tiene, proporcional
     * al kilo. Redondear baja a los diez céntimos, a favor del cliente.
     *
     * @return array{float, string}
     */
    private function cobrar(Producto $producto, Presentacion $suelta, float $unidades, bool $redondear): array
    {
        $fraccion = $producto->presentaciones->first(fn (Presentacion $p) => $p->se_vende
            && $p->factor < 1
            && $p->precio_venta > 0
            && abs($p->factor - $unidades) < self::TOLERANCIA);

        if ($fraccion !== null) {
            return [$fraccion->precio_venta, "precio de {$fraccion->nombre}"];
        }

        $exacto = round($unidades * $suelta->precio_venta, 2);

        if (! $redondear) {
            return [$exacto, 'proporcional'];
        }

        $abajo = floor($exacto * 10 + 0.000001) / 10;

        return [$abajo, abs($abajo - $exacto) < 0.001 ? 'proporcional' : 'redondeado a favor del cliente'];
    }

    /** @return array{float, float, string} */
    private function porMedidaChica(Producto $producto, Presentacion $suelta, float $valor, bool $redondear): array
    {
        $chica = $producto->unidad_base->medidaChica();

        if (abs($valor - round($valor)) > 0.00001) {
            throw new ErrorInventario("Escribe {$chica['nombre']} enteros.");
        }

        $unidades = $valor / $chica['por_unidad'];

        return [$unidades, ...$this->cobrar($producto, $suelta, $unidades, $redondear)];
    }

    /**
     * "Dame S/ 2 de arroz": se despacha lo que alcanza, redondeado hacia abajo a
     * la medida chica.
     *
     * @return array{float, float, string}
     */
    private function porMonto(Producto $producto, Presentacion $suelta, float $monto): array
    {
        if ($monto <= 0) {
            throw new ErrorInventario('Escribe cuánto pide el cliente.');
        }

        $porUnidad = $producto->unidad_base->medidaChica()['por_unidad'];
        $unidades = floor($monto / $suelta->precio_venta * $porUnidad + 0.000001) / $porUnidad;

        return [$unidades, $monto, 'lo que alcanza con ese monto'];
    }

    /** "12", "12.5", "0.125": hasta tres decimales, sin ceros de más. */
    private function texto(float $valor): string
    {
        return rtrim(rtrim(number_format($valor, 3, '.', ''), '0'), '.');
    }
}
