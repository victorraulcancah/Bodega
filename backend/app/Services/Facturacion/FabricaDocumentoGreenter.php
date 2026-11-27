<?php

namespace App\Services\Facturacion;

use App\Models\Comprobante;
use App\Models\ComprobanteDetalle;
use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use DateTime;
use Greenter\Model\Client\Client;
use Greenter\Model\Company\Address;
use Greenter\Model\Company\Company;
use Greenter\Model\DocumentInterface;
use Greenter\Model\Sale\Cuota;
use Greenter\Model\Sale\FormaPagos\FormaPagoContado;
use Greenter\Model\Sale\FormaPagos\FormaPagoCredito;
use Greenter\Model\Sale\Invoice;
use Greenter\Model\Sale\Legend;
use Greenter\Model\Sale\Note;
use Greenter\Model\Sale\SaleDetail;
use Luecano\NumeroALetras\NumeroALetras;

/**
 * Traduce un comprobante guardado al modelo de Greenter con el que se arma el XML.
 * Adaptado de SunatService (api-factu).
 */
class FabricaDocumentoGreenter
{
    private const LEYENDA_GRATUITA = 'TRANSFERENCIA GRATUITA DE UN BIEN Y/O SERVICIO PRESTADO GRATUITAMENTE';

    public function crear(Comprobante $comprobante, Empresa $empresa, ConfiguracionSunat $config): DocumentInterface
    {
        return $comprobante->tipo_doc->esNota()
            ? $this->nota($comprobante, $empresa, $config)
            : $this->venta($comprobante, $empresa, $config);
    }

    public function montoEnLetras(Comprobante $comprobante): string
    {
        $moneda = $comprobante->moneda === 'USD' ? 'DÓLARES' : 'SOLES';

        return (new NumeroALetras)->toInvoice($comprobante->total, 2, $moneda);
    }

    private function venta(Comprobante $c, Empresa $empresa, ConfiguracionSunat $config): Invoice
    {
        $invoice = new Invoice;

        $invoice->setUblVersion('2.1')
            ->setTipoOperacion('0101')
            ->setTipoDoc($c->tipo_doc->value)
            ->setSerie($c->serie)
            ->setCorrelativo((string) $c->numero)
            ->setFechaEmision(DateTime::createFromInterface($c->fecha_emision))
            ->setTipoMoneda($c->moneda)
            ->setCompany($this->emisor($empresa, $config))
            ->setClient($this->cliente($c))
            ->setDetails($this->detalles($c))
            ->setMtoOperGravadas($this->gravadas($c))
            ->setMtoIGV($c->igv)
            ->setTotalImpuestos($c->igv)
            ->setValorVenta($this->valorVenta($c))
            ->setSubTotal($c->total)
            ->setMtoImpVenta($c->total)
            ->setLegends($this->leyendas($c));

        $this->otrosTotales($invoice, $c);

        if ($c->forma_pago === 'credito') {
            $invoice->setFormaPago(new FormaPagoCredito($c->total))
                ->setCuotas(array_map(
                    fn (array $cuota) => (new Cuota)
                        ->setMonto((float) $cuota['monto'])
                        ->setFechaPago(new DateTime($cuota['fecha'])),
                    $c->cuotas ?? [],
                ));
        } else {
            $invoice->setFormaPago(new FormaPagoContado);
        }

        return $invoice;
    }

    private function nota(Comprobante $c, Empresa $empresa, ConfiguracionSunat $config): Note
    {
        $note = new Note;

        $note->setUblVersion('2.1')
            ->setTipoDoc($c->tipo_doc->value)
            ->setSerie($c->serie)
            ->setCorrelativo((string) $c->numero)
            ->setFechaEmision(DateTime::createFromInterface($c->fecha_emision))
            ->setTipoMoneda($c->moneda)
            ->setCompany($this->emisor($empresa, $config))
            ->setClient($this->cliente($c))
            ->setTipDocAfectado($c->afectado->tipo_doc->value)
            ->setNumDocfectado($c->afectado->numeroCompleto())
            ->setCodMotivo($c->motivo_codigo)
            ->setDesMotivo($c->motivo_descripcion)
            ->setDetails($this->detalles($c))
            ->setMtoOperGravadas($this->gravadas($c))
            ->setMtoIGV($c->igv)
            ->setTotalImpuestos($c->igv)
            ->setMtoImpVenta($c->total)
            ->setLegends($this->leyendas($c));

        $this->otrosTotales($note, $c);

        return $note;
    }

    private function otrosTotales(Invoice|Note $documento, Comprobante $c): void
    {
        if ($c->op_exoneradas > 0) {
            $documento->setMtoOperExoneradas($c->op_exoneradas);
        }

        if ($c->op_inafectas > 0) {
            $documento->setMtoOperInafectas($c->op_inafectas);
        }

        if ($c->op_gratuitas > 0) {
            $documento->setMtoOperGratuitas($c->op_gratuitas)->setMtoIGVGratuitas($c->igv_gratuitas);
        }
    }

    /** Si todo es gratuito no se informa: saldría un subtotal de IGV en cero. */
    private function gravadas(Comprobante $c): ?float
    {
        return ($c->op_gratuitas > 0 && $c->op_gravadas <= 0) ? null : $c->op_gravadas;
    }

    private function valorVenta(Comprobante $c): float
    {
        return round($c->op_gravadas + $c->op_exoneradas + $c->op_inafectas, 2);
    }

    /** @return array<int, SaleDetail> */
    private function detalles(Comprobante $c): array
    {
        return $c->detalles->map(function (ComprobanteDetalle $d) {
            $detalle = (new SaleDetail)
                ->setCodProducto($d->codigo)
                ->setUnidad($d->unidad)
                ->setCantidad($d->cantidad)
                ->setDescripcion($d->descripcion)
                ->setMtoBaseIgv($d->base)
                ->setPorcentajeIgv(str_starts_with($d->afectacion, '1') ? config('facturacion.igv') * 100 : 0)
                ->setIgv($d->igv)
                ->setTipAfeIgv($d->afectacion)
                ->setTotalImpuestos($d->igv)
                ->setMtoValorVenta($d->base)
                ->setMtoValorUnitario($d->valor_unitario)
                ->setMtoPrecioUnitario($d->precio_unitario);

            if ($d->valor_gratuito !== null) {
                $detalle->setMtoValorGratuito($d->valor_gratuito);
            }

            return $detalle;
        })->all();
    }

    /** @return array<int, Legend> */
    private function leyendas(Comprobante $c): array
    {
        $leyendas = [(new Legend)->setCode('1000')->setValue($this->montoEnLetras($c))];

        if ($c->op_gratuitas > 0) {
            $leyendas[] = (new Legend)->setCode('1002')->setValue(self::LEYENDA_GRATUITA);
        }

        return $leyendas;
    }

    private function emisor(Empresa $empresa, ConfiguracionSunat $config): Company
    {
        return (new Company)
            ->setRuc($empresa->ruc)
            ->setRazonSocial($config->razon_social)
            ->setNombreComercial($config->nombre_comercial)
            ->setAddress((new Address)
                ->setDireccion($config->direccion)
                ->setUbigueo($config->ubigeo)
                ->setDistrito($config->distrito)
                ->setProvincia($config->provincia)
                ->setDepartamento($config->departamento));
    }

    private function cliente(Comprobante $c): Client
    {
        $cliente = (new Client)
            ->setTipoDoc($c->cliente_tipo_doc)
            ->setNumDoc($c->cliente_num_doc)
            ->setRznSocial($c->cliente_nombre);

        if ($c->cliente_direccion) {
            $cliente->setAddress((new Address)->setDireccion($c->cliente_direccion));
        }

        return $cliente;
    }
}
