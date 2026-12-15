@php
    $numero = fn ($n) => rtrim(rtrim(number_format($n, 3, '.', ''), '0'), '.');
    $rebaja = $v->lineas->where('regalo', false)->sum('descuento');
    $direccion = $config ? "{$config->direccion} - {$config->distrito}, {$config->provincia}" : $empresa->direccion;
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
                    <div class="negocio">{{ $config?->nombre_comercial ?: $config?->razon_social ?: $empresa->nombre }}</div>
                    @if ($direccion)
                        <div>{{ $direccion }}</div>
                    @endif
                    @if ($empresa->telefono)
                        <div>Teléfono: {{ $empresa->telefono }}</div>
                    @endif
                </td>
                <td style="width: 40%;">
                    <div class="numero">
                        @if ($empresa->ruc)
                            <div class="fuerte" style="font-size: 11pt;">RUC {{ $empresa->ruc }}</div>
                        @endif
                        <div class="rotulo" style="margin-top: 5pt;">Nota de venta</div>
                        <div class="fuerte" style="font-size: 18pt;">{{ $v->numeroCompleto() }}</div>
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
                    <div class="dato fuerte">{{ $v->cliente ?: 'CLIENTES VARIOS' }}</div>
                </td>
                <td style="width: 34%;">
                    <div class="rotulo">Fecha</div>
                    <div class="dato">{{ $v->fecha->format('d/m/Y H:i') }}</div>
                </td>
            </tr>
        </table>
    </div>

    <table class="items">
        <thead>
            <tr>
                <th style="width: 18%;">Cant.</th>
                <th>Descripción</th>
                <th class="derecha" style="width: 14%;">P. unit.</th>
                <th class="derecha" style="width: 15%;">Importe</th>
            </tr>
        </thead>
        <tbody>
            @foreach ($v->lineas as $l)
                <tr class="{{ $loop->even ? 'par' : '' }}">
                    <td>
                        @if ($l->suelto)
                            {{ $numero($l->unidades_base) }} {{ $l->producto?->unidad_base->simbolo() }}
                        @else
                            {{ $numero($l->cantidad) }} x {{ $l->presentacion_nombre }}
                        @endif
                    </td>
                    <td>
                        {{ $l->producto_nombre }}
                        @if ($l->descuento > 0 && ! $l->regalo)
                            <div class="tenue" style="font-size: 8pt;">Descuento - {{ number_format($l->descuento, 2) }}</div>
                        @endif
                    </td>
                    <td class="derecha">{{ $l->suelto ? '' : number_format($l->importe / $l->cantidad, 2) }}</td>
                    <td class="derecha fuerte">{{ $l->regalo ? 'REGALO' : number_format($l->importe, 2) }}</td>
                </tr>
            @endforeach
        </tbody>
    </table>

    <table style="margin-top: 14pt;">
        <tr>
            <td style="width: 58%;"></td>
            <td style="width: 42%;">
                <table class="totales">
                    @if ($rebaja > 0)
                        <tr><td class="tenue">Subtotal</td><td class="derecha">S/ {{ number_format($v->total + $rebaja, 2) }}</td></tr>
                        <tr><td class="tenue">Descuento</td><td class="derecha">- S/ {{ number_format($rebaja, 2) }}</td></tr>
                    @endif
                    <tr><td class="tenue">Pago</td><td class="derecha">{{ $v->medio_pago_nombre }}</td></tr>
                    @if ($v->recibido !== null)
                        <tr><td class="tenue">Recibido</td><td class="derecha">S/ {{ number_format($v->recibido, 2) }}</td></tr>
                        <tr><td class="tenue">Vuelto</td><td class="derecha">S/ {{ number_format($v->vuelto, 2) }}</td></tr>
                    @endif
                </table>
                <div class="total">
                    <table>
                        <tr><td>TOTAL</td><td class="derecha">S/ {{ number_format($v->total, 2) }}</td></tr>
                    </table>
                </div>
            </td>
        </tr>
    </table>

    <div class="centro tenue" style="margin-top: 16pt;">No es un comprobante de pago.</div>
    @if ($v->anulada_el)
        <div class="aviso">VENTA ANULADA</div>
    @else
        <div class="gracias">¡Gracias por su compra!</div>
    @endif
</body>
</html>
