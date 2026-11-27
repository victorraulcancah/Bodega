<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <style>
        @page { margin: 30pt; }
        body { margin: 0; font-family: 'DejaVu Sans'; font-size: 9pt; color: #111827; line-height: 1.35; }
        table { width: 100%; border-collapse: collapse; }
        td, th { vertical-align: top; }
        .derecha { text-align: right; }
        .centro { text-align: center; }
        .fuerte { font-weight: bold; }
        .caja { border: 1.5px solid #1d4ed8; border-radius: 6px; padding: 10pt; text-align: center; }
        .bloque { border: 1px solid #cbd5e1; border-radius: 6px; padding: 8pt; margin-top: 12pt; }
        .items { margin-top: 12pt; }
        .items th { background: #1d4ed8; color: #fff; padding: 5pt; font-size: 8pt; text-align: left; }
        .items td { border-bottom: 1px solid #e2e8f0; padding: 5pt; }
        .items .derecha { text-align: right; }
        .totales td { padding: 2pt 5pt; }
        .aviso { border: 1.5px solid #b91c1c; color: #b91c1c; padding: 6pt; margin-top: 10pt; font-weight: bold; text-align: center; }
    </style>
</head>
<body>
    <table>
        <tr>
            <td style="width: 62%; padding-right: 12pt;">
                <div class="fuerte" style="font-size: 15pt;">{{ $config->nombre_comercial ?: $config->razon_social }}</div>
                @if ($config->nombre_comercial)
                    <div>{{ $config->razon_social }}</div>
                @endif
                <div>{{ $config->direccion }}</div>
                <div>{{ $config->distrito }} - {{ $config->provincia }} - {{ $config->departamento }}</div>
                @if ($empresa->telefono)
                    <div>Teléfono: {{ $empresa->telefono }}</div>
                @endif
            </td>
            <td style="width: 38%;">
                <div class="caja">
                    <div class="fuerte" style="font-size: 11pt;">RUC {{ $empresa->ruc }}</div>
                    <div class="fuerte" style="margin: 5pt 0;">{{ $c->tipo_doc->nombre() }}</div>
                    <div class="fuerte" style="font-size: 14pt;">{{ $c->numeroCompleto() }}</div>
                </div>
            </td>
        </tr>
    </table>

    <div class="bloque">
        <table>
            <tr>
                <td style="width: 68%;">
                    <div><span class="fuerte">Cliente:</span> {{ $c->cliente_nombre }}</div>
                    <div><span class="fuerte">{{ $c->cliente_tipo_doc === '6' ? 'RUC' : ($c->cliente_tipo_doc === '1' ? 'DNI' : 'Documento') }}:</span> {{ $c->cliente_num_doc }}</div>
                    @if ($c->cliente_direccion)
                        <div><span class="fuerte">Dirección:</span> {{ $c->cliente_direccion }}</div>
                    @endif
                </td>
                <td style="width: 32%;">
                    <div><span class="fuerte">Emisión:</span> {{ $c->fecha_emision->format('d/m/Y H:i') }}</div>
                    <div><span class="fuerte">Moneda:</span> {{ $c->moneda === 'USD' ? 'Dólares' : 'Soles' }}</div>
                    <div><span class="fuerte">Forma de pago:</span> {{ ucfirst($c->forma_pago) }}</div>
                </td>
            </tr>
        </table>
        @if ($c->afectado)
            <div style="margin-top: 4pt;"><span class="fuerte">Documento que modifica:</span> {{ $c->afectado->numeroCompleto() }}</div>
            <div><span class="fuerte">Motivo:</span> {{ $c->motivo_codigo }} - {{ $c->motivo_descripcion }}</div>
        @endif
    </div>

    <table class="items">
        <thead>
            <tr>
                <th style="width: 10%;">Cant.</th>
                <th style="width: 8%;">Und.</th>
                <th style="width: 12%;">Código</th>
                <th style="width: 44%;">Descripción</th>
                <th class="derecha" style="width: 13%; text-align: right;">P. unit.</th>
                <th class="derecha" style="width: 13%; text-align: right;">Importe</th>
            </tr>
        </thead>
        <tbody>
            @foreach ($c->detalles as $d)
                <tr>
                    <td>{{ rtrim(rtrim(number_format($d->cantidad, 3, '.', ''), '0'), '.') }}</td>
                    <td>{{ $d->unidad }}</td>
                    <td>{{ $d->codigo }}</td>
                    <td>{{ $d->descripcion }}{{ $d->valor_gratuito !== null ? ' (gratuito)' : '' }}</td>
                    <td class="derecha">{{ number_format($d->valor_gratuito ?? $d->precio_unitario, 2) }}</td>
                    <td class="derecha">{{ number_format($d->total, 2) }}</td>
                </tr>
            @endforeach
        </tbody>
    </table>

    <table style="margin-top: 12pt;">
        <tr>
            <td style="width: 62%; padding-right: 12pt;">
                <div class="fuerte">SON: {{ $letras }}</div>
                @foreach ($c->cuotas ?? [] as $cuota)
                    <div>Cuota {{ $loop->iteration }}: {{ $simbolo }} {{ number_format($cuota['monto'], 2) }} - vence {{ \Carbon\Carbon::parse($cuota['fecha'])->format('d/m/Y') }}</div>
                @endforeach
                <table style="margin-top: 10pt;">
                    <tr>
                        <td style="width: 100pt;"><img src="{{ $qr }}" style="width: 90pt; height: 90pt;" alt="QR"></td>
                        <td style="padding-left: 6pt; font-size: 8pt;">
                            <div>Representación impresa de la {{ mb_strtolower($c->tipo_doc->nombre()) }}.</div>
                            <div style="margin-top: 4pt; word-wrap: break-word;">Hash: {{ $c->hash }}</div>
                        </td>
                    </tr>
                </table>
            </td>
            <td style="width: 38%;">
                <table class="totales">
                    @foreach (['Op. gravadas' => $c->op_gravadas, 'Op. exoneradas' => $c->op_exoneradas, 'Op. inafectas' => $c->op_inafectas, 'Op. gratuitas' => $c->op_gratuitas] as $etiqueta => $monto)
                        @if ($monto > 0)
                            <tr><td>{{ $etiqueta }}</td><td class="derecha">{{ $simbolo }} {{ number_format($monto, 2) }}</td></tr>
                        @endif
                    @endforeach
                    <tr><td>IGV 18%</td><td class="derecha">{{ $simbolo }} {{ number_format($c->igv, 2) }}</td></tr>
                    <tr class="fuerte" style="font-size: 12pt;"><td>TOTAL</td><td class="derecha">{{ $simbolo }} {{ number_format($c->total, 2) }}</td></tr>
                </table>
            </td>
        </tr>
    </table>

    @if ($c->entorno === \App\Enums\EntornoSunat::Beta)
        <div class="aviso">DOCUMENTO DE PRUEBA - SIN VALOR TRIBUTARIO</div>
    @endif
    @if ($c->estado === \App\Enums\EstadoSunat::Rechazado)
        <div class="aviso">RECHAZADO POR SUNAT - SIN VALOR</div>
    @endif
</body>
</html>
