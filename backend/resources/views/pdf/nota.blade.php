@php($ancha = $formato === 'a4')
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <style>
        @page { margin: {{ $ancha ? '36pt' : '8pt 8pt' }}; }
        body { margin: 0; font-family: Helvetica; font-size: {{ $ancha ? '10pt' : '7.5pt' }}; color: #000; line-height: 1.3; }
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
        <div class="fuerte" style="font-size: {{ $ancha ? '15pt' : '9pt' }};">{{ $config?->nombre_comercial ?: $config?->razon_social ?: $empresa->nombre }}</div>
        @if ($empresa->ruc)
            <div>RUC {{ $empresa->ruc }}</div>
        @endif
        @if ($config)
            <div>{{ $config->direccion }} - {{ $config->distrito }}, {{ $config->provincia }}</div>
        @endif
        <div class="linea"></div>
        <div class="fuerte">NOTA DE VENTA</div>
        <div class="fuerte" style="font-size: {{ $ancha ? '13pt' : '10pt' }};">{{ $v->numeroCompleto() }}</div>
    </div>

    <div class="linea"></div>
    <div>Fecha: {{ $v->fecha->format('d/m/Y H:i') }}</div>
    @if ($v->cliente)
        <div>Cliente: {{ $v->cliente }}</div>
    @endif

    <div class="linea"></div>
    <table>
        @foreach ($v->lineas as $l)
            <tr>
                <td colspan="2">{{ $l->producto_nombre }}</td>
            </tr>
            <tr>
                @if ($l->suelto)
                    <td>{{ rtrim(rtrim(number_format($l->unidades_base, 3, '.', ''), '0'), '.') }} {{ $l->producto?->unidad_base->simbolo() }}</td>
                @else
                    <td>{{ rtrim(rtrim(number_format($l->cantidad, 3, '.', ''), '0'), '.') }} x {{ $l->presentacion_nombre }} a {{ number_format($l->importe / $l->cantidad, 2) }}</td>
                @endif
                <td class="derecha">{{ $l->regalo ? 'REGALO' : number_format($l->importe, 2) }}</td>
            </tr>
            @if ($l->descuento > 0 && ! $l->regalo)
                <tr>
                    <td>Descuento</td>
                    <td class="derecha">- {{ number_format($l->descuento, 2) }}</td>
                </tr>
            @endif
        @endforeach
    </table>

    <div class="linea"></div>
    <table>
        @php($rebaja = $v->lineas->where('regalo', false)->sum('descuento'))
        @if ($rebaja > 0)
            <tr><td>Subtotal</td><td class="derecha">S/ {{ number_format($v->total + $rebaja, 2) }}</td></tr>
            <tr><td>Descuento</td><td class="derecha">- S/ {{ number_format($rebaja, 2) }}</td></tr>
        @endif
        <tr class="fuerte total" style="font-size: {{ $ancha ? '13pt' : '9.5pt' }};"><td>TOTAL</td><td class="derecha">S/ {{ number_format($v->total, 2) }}</td></tr>
        <tr><td>Pago</td><td class="derecha">{{ $v->medio_pago_nombre }}</td></tr>
        @if ($v->recibido !== null)
            <tr><td>Recibido</td><td class="derecha">S/ {{ number_format($v->recibido, 2) }}</td></tr>
            <tr><td>Vuelto</td><td class="derecha">S/ {{ number_format($v->vuelto, 2) }}</td></tr>
        @endif
    </table>

    <div class="linea"></div>
    <div class="centro">
        <div>No es un comprobante de pago.</div>
        @if ($v->anulada_el)
            <div class="aviso">VENTA ANULADA</div>
        @else
            <div>¡Gracias por su compra!</div>
        @endif
    </div>
</body>
</html>
