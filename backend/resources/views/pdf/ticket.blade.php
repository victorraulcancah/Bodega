<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <style>
        @page { margin: 8pt 8pt; }
        body { margin: 0; font-family: Helvetica; font-size: 8pt; color: #000; line-height: 1.25; }
        .centro { text-align: center; }
        .derecha { text-align: right; }
        .fuerte { font-weight: bold; }
        .linea { border-top: 1px dashed #000; margin: 6pt 0; }
        .total td { border-top: 1.5px solid #000; border-bottom: 1.5px solid #000; padding: 4pt 0; }
        table { width: 100%; border-collapse: collapse; }
        td { vertical-align: top; padding: 1pt 0; }
        .aviso { border: 1px solid #000; padding: 3pt; margin-top: 4pt; font-weight: bold; }
    </style>
</head>
<body>
    <div class="centro">
        <div class="fuerte" style="font-size: 11pt;">{{ $config->nombre_comercial ?: $config->razon_social }}</div>
        @if ($config->nombre_comercial)
            <div>{{ $config->razon_social }}</div>
        @endif
        <div>RUC {{ $empresa->ruc }}</div>
        <div>{{ $config->direccion }} - {{ $config->distrito }}, {{ $config->provincia }}</div>
        <div class="linea"></div>
        <div class="fuerte">{{ $c->tipo_doc->nombre() }}</div>
        <div class="fuerte" style="font-size: 10pt;">{{ $c->numeroCompleto() }}</div>
    </div>

    <div class="linea"></div>
    <div>Fecha: {{ $c->fecha_emision->format('d/m/Y H:i') }}</div>
    <div>Cliente: {{ $c->cliente_nombre }}</div>
    @if ($c->cliente_num_doc !== '00000000')
        <div>{{ $c->cliente_tipo_doc === '6' ? 'RUC' : ($c->cliente_tipo_doc === '1' ? 'DNI' : 'Doc.') }}: {{ $c->cliente_num_doc }}</div>
    @endif
    @if ($c->cliente_direccion)
        <div>Dirección: {{ $c->cliente_direccion }}</div>
    @endif
    @if ($c->afectado)
        <div>Modifica: {{ $c->afectado->numeroCompleto() }}</div>
        <div>Motivo: {{ $c->motivo_descripcion }}</div>
    @endif

    <div class="linea"></div>
    <table>
        @foreach ($c->detalles as $d)
            <tr>
                <td colspan="2">{{ $d->descripcion }}</td>
            </tr>
            <tr>
                <td>{{ rtrim(rtrim(number_format($d->cantidad, 3, '.', ''), '0'), '.') }} {{ ['NIU' => 'und', 'KGM' => 'kg', 'ZZ' => 'serv'][$d->unidad] ?? $d->unidad }} x {{ number_format($d->valor_gratuito ?? $d->precio_unitario, 2) }}{{ $d->valor_gratuito !== null ? ' (gratuito)' : '' }}</td>
                <td class="derecha">{{ number_format($d->total, 2) }}</td>
            </tr>
        @endforeach
    </table>

    <div class="linea"></div>
    <table>
        @foreach (['Op. gravadas' => $c->op_gravadas, 'Op. exoneradas' => $c->op_exoneradas, 'Op. inafectas' => $c->op_inafectas, 'Op. gratuitas' => $c->op_gratuitas] as $etiqueta => $monto)
            @if ($monto > 0)
                <tr><td>{{ $etiqueta }}</td><td class="derecha">{{ $simbolo }} {{ number_format($monto, 2) }}</td></tr>
            @endif
        @endforeach
        <tr><td>IGV 18%</td><td class="derecha">{{ $simbolo }} {{ number_format($c->igv, 2) }}</td></tr>
        <tr class="fuerte total" style="font-size: 11pt;"><td>TOTAL</td><td class="derecha">{{ $simbolo }} {{ number_format($c->total, 2) }}</td></tr>
    </table>
    <div style="margin-top: 3pt;">SON: {{ $letras }}</div>

    <div>Forma de pago: {{ ucfirst($c->forma_pago) }}</div>
    @foreach ($c->cuotas ?? [] as $cuota)
        <div>Cuota {{ $loop->iteration }}: {{ $simbolo }} {{ number_format($cuota['monto'], 2) }} - {{ \Carbon\Carbon::parse($cuota['fecha'])->format('d/m/Y') }}</div>
    @endforeach

    <div class="linea"></div>
    <div class="centro">
        <img src="{{ $qr }}" style="width: 85pt; height: 85pt;" alt="QR">
        <div style="word-wrap: break-word;">Hash: {{ $c->hash }}</div>
        <div>Representación impresa de la {{ mb_strtolower($c->tipo_doc->nombre()) }}</div>
        @if ($c->entorno === \App\Enums\EntornoSunat::Beta)
            <div class="aviso">DOCUMENTO DE PRUEBA - SIN VALOR TRIBUTARIO</div>
        @endif
        @if ($c->estado === \App\Enums\EstadoSunat::Rechazado)
            <div class="aviso">RECHAZADO POR SUNAT - SIN VALOR</div>
        @endif
    </div>
</body>
</html>
