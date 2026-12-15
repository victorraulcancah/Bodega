<?php

namespace App\Services\Facturacion;

use App\Models\Comprobante;
use App\Models\Empresa;
use App\Models\Venta;
use App\Repositories\Interfaces\ConfiguracionSunatRepositoryInterface;
use App\Services\Interfaces\GeneradorPdfInterface;
use BaconQrCode\Renderer\GDLibRenderer;
use BaconQrCode\Writer;
use Dompdf\Dompdf;
use Dompdf\Options;

class GeneradorPdfDompdf implements GeneradorPdfInterface
{
    /** 80 mm en puntos (1 mm = 2.8346 pt). */
    private const ANCHO_TICKET = 226.77;

    public function __construct(
        private readonly ConfiguracionSunatRepositoryInterface $configuraciones,
        private readonly FabricaDocumentoGreenter $fabrica,
        private readonly DatosQr $qr,
    ) {}

    public function generar(Comprobante $comprobante, string $formato): string
    {
        $comprobante->loadMissing('detalles', 'afectado', 'empresa');
        $empresa = $comprobante->empresa;

        $html = view("pdf.{$formato}", [
            'c' => $comprobante,
            'empresa' => $empresa,
            'config' => $this->configuraciones->deEmpresa($empresa->id),
            'letras' => $this->fabrica->montoEnLetras($comprobante),
            'qr' => $this->imagenQr($this->qr->texto($comprobante, $empresa->ruc)),
            'simbolo' => $comprobante->moneda === 'USD' ? 'US$' : 'S/',
        ])->render();

        return $this->imprimir($html, $formato);
    }

    public function estadoDeCuenta(int $empresaId, array $estado): string
    {
        return $this->imprimir(view('pdf.estado_cuenta', [
            'e' => $estado,
            'empresa' => Empresa::findOrFail($empresaId),
            'config' => $this->configuraciones->deEmpresa($empresaId),
        ])->render(), 'a4');
    }

    public function notaDeVenta(Venta $venta, string $formato): string
    {
        $venta->loadMissing('lineas.producto:id,unidad_base', 'empresa');

        return $this->imprimir(view($formato === 'a4' ? 'pdf.nota_a4' : 'pdf.nota', [
            'v' => $venta,
            'empresa' => $venta->empresa,
            // Con datos de SUNAT sale el nombre comercial y la dirección.
            'config' => $this->configuraciones->deEmpresa($venta->empresa_id),
            'formato' => $formato,
        ])->render(), $formato);
    }

    private function imprimir(string $html, string $formato): string
    {
        if ($formato === 'a4') {
            return $this->render($html, 'A4')->output();
        }

        // El rollo no tiene páginas: se mide el contenido y se usa ese alto.
        $alto = 0.0;
        $this->render($html, [0, 0, self::ANCHO_TICKET, 3000], function ($frame) use (&$alto) {
            if ($frame->get_node()->nodeName === 'body') {
                $alto = $frame->get_margin_height();
            }
        });

        return $this->render($html, [0, 0, self::ANCHO_TICKET, ceil($alto) + 20])->output();
    }

    /** @param string|array<int, float> $papel */
    private function render(string $html, string|array $papel, ?callable $alTerminarCuadro = null): Dompdf
    {
        $opciones = new Options;
        // Sin acceso a internet ni PHP dentro de la plantilla.
        $opciones->set('isRemoteEnabled', false);
        $opciones->set('isPhpEnabled', false);
        $opciones->set('defaultFont', 'DejaVu Sans');
        $opciones->set('tempDir', storage_path('framework/cache'));
        $opciones->set('fontCache', storage_path('framework/cache'));

        $pdf = new Dompdf($opciones);

        if ($alTerminarCuadro) {
            $pdf->setCallbacks([['event' => 'end_frame', 'f' => $alTerminarCuadro]]);
        }

        $pdf->setPaper($papel);
        $pdf->loadHtml($html, 'UTF-8');
        $pdf->render();

        return $pdf;
    }

    private function imagenQr(string $texto): string
    {
        $png = (new Writer(new GDLibRenderer(240, 1)))->writeString($texto);

        return 'data:image/png;base64,'.base64_encode($png);
    }
}
