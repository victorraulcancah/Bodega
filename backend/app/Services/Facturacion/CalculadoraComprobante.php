<?php

namespace App\Services\Facturacion;

/**
 * Calcula líneas y totales. El precio que llega incluye IGV y es lo que paga el
 * cliente: la base se obtiene a partir de él y el IGV es la diferencia, así el
 * total nunca se mueve un céntimo por redondeos.
 */
class CalculadoraComprobante
{
    /**
     * @param array<int, array<string, mixed>> $items
     * @return array{lineas: array<int, array<string, mixed>>, totales: array<string, float>}
     */
    public function calcular(array $items): array
    {
        $tasa = (float) config('facturacion.igv');
        $gratuitas = config('facturacion.afectaciones_gratuitas');

        // Se acumula en céntimos para no arrastrar errores de coma flotante.
        $suma = array_fill_keys(['op_gravadas', 'op_exoneradas', 'op_inafectas', 'op_gratuitas', 'igv_gratuitas', 'igv', 'total'], 0);
        $lineas = [];

        foreach ($items as $item) {
            $cantidad = (float) $item['cantidad'];
            $afectacion = (string) ($item['afectacion'] ?? $this->afectacionDe($item['tipo_igv'] ?? 'gravado'));
            $gravado = str_starts_with($afectacion, '1');

            $linea = [
                'codigo' => $item['codigo'] ?? null,
                'descripcion' => $item['descripcion'],
                'unidad' => $item['unidad'] ?? 'NIU',
                'cantidad' => $cantidad,
                'afectacion' => $afectacion,
                'precio_unitario' => 0.0,
                'valor_unitario' => 0.0,
                'valor_gratuito' => null,
            ];

            if (in_array($afectacion, $gratuitas, true)) {
                // No se cobra: se declara el valor referencial (sin IGV) y su IGV aparte.
                $valor = (float) $item['valor_gratuito'];
                $base = $this->centimos($valor * $cantidad);
                $igv = $gravado ? (int) round($base * $tasa) : 0;

                $linea['valor_gratuito'] = $valor;
                $total = 0;
                $suma['op_gratuitas'] += $base;
                $suma['igv_gratuitas'] += $igv;
            } else {
                $precio = (float) $item['precio'];
                $total = $this->centimos($precio * $cantidad);
                $base = $gravado ? (int) round($total / (1 + $tasa)) : $total;
                $igv = $total - $base;

                $linea['precio_unitario'] = $precio;
                $linea['valor_unitario'] = $gravado ? round($base / 100 / $cantidad, 10) : $precio;

                $grupo = $gravado ? 'op_gravadas' : (str_starts_with($afectacion, '2') ? 'op_exoneradas' : 'op_inafectas');
                $suma[$grupo] += $base;
                $suma['igv'] += $igv;
                $suma['total'] += $total;
            }

            $lineas[] = [...$linea, 'base' => $base / 100, 'igv' => $igv / 100, 'total' => $total / 100];
        }

        return ['lineas' => $lineas, 'totales' => array_map(fn (int $c) => $c / 100, $suma)];
    }

    private function centimos(float $monto): int
    {
        return (int) round(round($monto, 2) * 100);
    }

    private function afectacionDe(string $tipo): string
    {
        return match ($tipo) {
            'exonerado' => '20',
            'inafecto' => '30',
            default => '10',
        };
    }
}
