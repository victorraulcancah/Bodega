<?php

namespace App\Services\Inventario;

use App\Models\Producto;

/** Lo que pasa (o pasaría) con una línea de compra o de venta. */
final class ResultadoLinea
{
    public function __construct(
        public readonly Producto $producto,
        public readonly string $presentacion,
        public readonly float $cantidad,
        public readonly float $unidadesBase,
        public readonly float $importe,
        public readonly float $stockResultante,
        public readonly float $costoPromedio,
        public readonly ?float $ganancia = null,
        public readonly bool $suelto = false,
        /** Cómo se calculó el precio de lo suelto. */
        public readonly ?string $regla = null,
        /** Código de unidad de SUNAT (NIU, KGM…). */
        public readonly string $unidadSunat = 'NIU',
        public readonly ?int $presentacionId = null,
        /** Solo al corregir: si el producto declara otro IGV que el de ahora. */
        public readonly ?string $tipoIgv = null,
        /** Lo que se rebajó, o lo que vale lo regalado. */
        public readonly float $descuento = 0,
        public readonly bool $regalo = false,
    ) {}

    /** La misma línea con un descuento más: se cobra menos y se gana menos. */
    public function conDescuentoExtra(float $extra): self
    {
        return new self(
            producto: $this->producto,
            presentacion: $this->presentacion,
            cantidad: $this->cantidad,
            unidadesBase: $this->unidadesBase,
            importe: round($this->importe - $extra, 2),
            stockResultante: $this->stockResultante,
            costoPromedio: $this->costoPromedio,
            ganancia: $this->ganancia === null ? null : round($this->ganancia - $extra, 2),
            suelto: $this->suelto,
            regla: $this->regla,
            unidadSunat: $this->unidadSunat,
            presentacionId: $this->presentacionId,
            tipoIgv: $this->tipoIgv,
            descuento: round($this->descuento + $extra, 2),
            regalo: $this->regalo,
        );
    }
}
