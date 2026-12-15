@php
    $soles = fn ($n) => number_format($n, 2);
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
                    @if ($config?->direccion ?: $empresa->direccion)
                        <div>{{ $config?->direccion ?: $empresa->direccion }}</div>
                    @endif
                    @if ($empresa->telefono)
                        <div>Teléfono: {{ $empresa->telefono }}</div>
                    @endif
                </td>
                <td style="width: 40%;">
                    <div class="numero">
                        <div class="rotulo">Estado de cuenta</div>
                        <div class="fuerte" style="font-size: 13pt; margin-top: 4pt;">{{ now()->format('d/m/Y') }}</div>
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
                    <div class="dato fuerte">{{ $e['cliente']['nombre'] }}</div>
                    @if ($e['cliente']['documento'])
                        <div class="rotulo">Documento</div>
                        <div class="dato">{{ $e['cliente']['documento'] }}</div>
                    @endif
                </td>
                <td style="width: 34%;">
                    @if ($e['cliente']['limite_credito'] !== null)
                        <div class="rotulo">Línea de crédito</div>
                        <div class="dato">S/ {{ $soles($e['cliente']['limite_credito']) }}</div>
                        <div class="rotulo">Disponible</div>
                        <div class="dato">S/ {{ $soles($e['disponible']) }}</div>
                    @endif
                </td>
            </tr>
        </table>
    </div>

    <table class="items">
        <thead>
            <tr>
                <th style="width: 17%;">Fecha</th>
                <th>Detalle</th>
                <th class="derecha" style="width: 13%;">Cargo</th>
                <th class="derecha" style="width: 13%;">Abono</th>
                <th class="derecha" style="width: 14%;">Saldo</th>
            </tr>
        </thead>
        <tbody>
            @forelse ($e['movimientos'] as $m)
                <tr class="{{ $loop->even ? 'par' : '' }}">
                    <td class="tenue">{{ \Carbon\Carbon::parse($m['fecha'])->format('d/m/y H:i') }}</td>
                    <td>{{ $m['concepto'] }}</td>
                    <td class="derecha">{{ $m['cargo'] > 0 ? $soles($m['cargo']) : '' }}</td>
                    <td class="derecha">{{ $m['abono'] > 0 ? $soles($m['abono']) : '' }}</td>
                    <td class="derecha fuerte">{{ $soles($m['saldo']) }}</td>
                </tr>
            @empty
                <tr><td colspan="5" class="centro tenue">Sin movimientos.</td></tr>
            @endforelse
        </tbody>
    </table>

    <table style="margin-top: 14pt;">
        <tr>
            <td style="width: 52%;" class="tenue">Un saldo negativo es dinero a favor del cliente.</td>
            <td style="width: 48%;">
                <div class="total">
                    <table>
                        <tr>
                            <td>{{ $e['a_favor'] > 0 ? 'A FAVOR' : 'DEBE' }}</td>
                            <td class="derecha">S/ {{ $soles($e['a_favor'] > 0 ? $e['a_favor'] : $e['deuda']) }}</td>
                        </tr>
                    </table>
                </div>
            </td>
        </tr>
    </table>
</body>
</html>
