@php
    $unidades = ['NIU' => 'und', 'KGM' => 'kg', 'GRM' => 'g', 'LTR' => 'L', 'MLT' => 'ml', 'MTR' => 'm', 'ZZ' => 'serv'];
    $conCodigo = $c->detalles->contains(fn ($d) => filled($d->codigo));
    $sinDocumento = $c->cliente_num_doc === '00000000';
    $tipoDocumento = $c->cliente_tipo_doc === '6' ? 'RUC' : ($c->cliente_tipo_doc === '1' ? 'DNI' : 'Documento');
@endphp
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    @include('pdf.partes.a4_estilos')
</head>
<body>
    <div class="cabecera">
        <table>
            <tr>
                <td style="width: 60%; padding-right: 14pt;">
                    <div class="negocio">{{ $config->nombre_comercial ?: $config->razon_social }}</div>
                    @if ($config->nombre_comercial)
                        <div class="fuerte">{{ $config->razon_social }}</div>
                    @endif
                    <div>{{ $config->direccion }}</div>
                    <div>{{ $config->distrito }} - {{ $config->provincia }} - {{ $config->departamento }}</div>
                    @if ($empresa->telefono)
                        <div>Teléfono: {{ $empresa->telefono }}</div>
                    @endif
                </td>
                <td style="width: 40%;">
                    <div class="numero">
                        <div class="fuerte" style="font-size: 11pt;">RUC {{ $empresa->ruc }}</div>
                        <div class="rotulo" style="margin-top: 5pt;">{{ $c->tipo_doc->nombre() }}</div>
                        <div class="fuerte" style="font-size: 18pt;">{{ $c->numeroCompleto() }}</div>
                    </div>
                </td>
            </tr>
        </table>
    </div>

    <div class="tarjeta">
        <table>
            <tr>
                <td style="width: 66%; padding-right: 10pt;">
                    <div class="rotulo">Cliente</div>
                    <div class="dato fuerte">{{ $c->cliente_nombre }}</div>
                    @unless ($sinDocumento)
                        <div class="rotulo">{{ $tipoDocumento }}</div>
                        <div class="dato">{{ $c->cliente_num_doc }}</div>
                    @endunless
                    @if ($c->cliente_direccion)
                        <div class="rotulo">Dirección</div>
                        <div class="dato">{{ $c->cliente_direccion }}</div>
                    @endif
                </td>
                <td style="width: 34%;">
                    <div class="rotulo">Emisión</div>
                    <div class="dato">{{ $c->fecha_emision->format('d/m/Y H:i') }}</div>
                    <div class="rotulo">Forma de pago</div>
                    <div class="dato">{{ ucfirst($c->forma_pago) }} - {{ $c->moneda === 'USD' ? 'Dólares' : 'Soles' }}</div>
                </td>
            </tr>
        </table>
        @if ($c->afectado)
            <div><span class="fuerte">Documento que modifica:</span> {{ $c->afectado->numeroCompleto() }}</div>
            <div><span class="fuerte">Motivo:</span> {{ $c->motivo_codigo }} - {{ $c->motivo_descripcion }}</div>
        @endif
    </div>

    <table class="items">
        <thead>
            <tr>
                <th style="width: 9%;">Cant.</th>
                <th style="width: 8%;">Und.</th>
                @if ($conCodigo)
                    <th style="width: 14%;">Código</th>
                @endif
                <th>Descripción</th>
                <th class="derecha" style="width: 13%;">P. unit.</th>
                <th class="derecha" style="width: 14%;">Importe</th>
            </tr>
        </thead>
        <tbody>
            @foreach ($c->detalles as $d)
                <tr class="{{ $loop->even ? 'par' : '' }}">
                    <td>{{ rtrim(rtrim(number_format($d->cantidad, 3, '.', ''), '0'), '.') }}</td>
                    <td class="tenue">{{ $unidades[$d->unidad] ?? $d->unidad }}</td>
                    @if ($conCodigo)
                        <td class="tenue">{{ $d->codigo }}</td>
                    @endif
                    <td>{{ $d->descripcion }}{{ $d->valor_gratuito !== null ? ' (gratuito)' : '' }}</td>
                    <td class="derecha">{{ number_format($d->valor_gratuito ?? $d->precio_unitario, 2) }}</td>
                    <td class="derecha fuerte">{{ number_format($d->total, 2) }}</td>
                </tr>
            @endforeach
        </tbody>
    </table>

    <table style="margin-top: 14pt;">
        <tr>
            <td style="width: 58%; padding-right: 14pt;">
                <div class="rotulo">Son</div>
                <div class="fuerte">{{ $letras }}</div>
                @foreach ($c->cuotas ?? [] as $cuota)
                    <div>Cuota {{ $loop->iteration }}: {{ $simbolo }} {{ number_format($cuota['monto'], 2) }} - vence {{ \Carbon\Carbon::parse($cuota['fecha'])->format('d/m/Y') }}</div>
                @endforeach
            </td>
            <td style="width: 42%;">
                <table class="totales">
                    @foreach (['Op. gravadas' => $c->op_gravadas, 'Op. exoneradas' => $c->op_exoneradas, 'Op. inafectas' => $c->op_inafectas, 'Op. gratuitas' => $c->op_gratuitas] as $etiqueta => $monto)
                        @if ($monto > 0)
                            <tr><td class="tenue">{{ $etiqueta }}</td><td class="derecha">{{ $simbolo }} {{ number_format($monto, 2) }}</td></tr>
                        @endif
                    @endforeach
                    <tr><td class="tenue">IGV 18%</td><td class="derecha">{{ $simbolo }} {{ number_format($c->igv, 2) }}</td></tr>
                </table>
                <div class="total">
                    <table>
                        <tr><td>TOTAL</td><td class="derecha">{{ $simbolo }} {{ number_format($c->total, 2) }}</td></tr>
                    </table>
                </div>
            </td>
        </tr>
    </table>

    <div class="tarjeta">
        <table>
            <tr>
                <td style="width: 96pt;"><img src="{{ $qr }}" style="width: 86pt; height: 86pt;" alt="QR"></td>
                <td style="padding-left: 10pt; font-size: 8.5pt; vertical-align: middle;">
                    <div>Representación impresa de la {{ mb_strtolower($c->tipo_doc->nombre()) }}.</div>
                    <div class="tenue" style="margin-top: 5pt; word-wrap: break-word;">Hash: {{ $c->hash }}</div>
                </td>
            </tr>
        </table>
    </div>

    @if ($c->entorno === \App\Enums\EntornoSunat::Beta)
        <div class="aviso">DOCUMENTO DE PRUEBA - SIN VALOR TRIBUTARIO</div>
    @endif
    @if ($c->estado === \App\Enums\EstadoSunat::Rechazado)
        <div class="aviso">RECHAZADO POR SUNAT - SIN VALOR</div>
    @else
        <div class="gracias">¡Gracias por su compra!</div>
    @endif
</body>
</html>
