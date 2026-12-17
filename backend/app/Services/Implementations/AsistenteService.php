<?php

namespace App\Services\Implementations;

use App\Enums\EstadoSunat;
use App\Enums\TipoAbono;
use App\Enums\TipoContacto;
use App\Models\Compra;
use App\Models\Comprobante;
use App\Models\Contacto;
use App\Models\Deuda;
use App\Models\Producto;
use App\Models\User;
use App\Models\Venta;
use App\Repositories\Interfaces\ReporteRepositoryInterface;
use App\Services\Interfaces\AsistenteServiceInterface;
use App\Services\Interfaces\CajaServiceInterface;
use App\Services\Interfaces\CuentaServiceInterface;
use App\Support\GuiasDeUso;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Support\Carbon;
use Illuminate\Support\Str;

/**
 * Reconoce la pregunta por sus palabras, consulta los datos sin cambiar nada y
 * contesta solo lo que el rol de la persona deja ver.
 */
class AsistenteService implements AsistenteServiceInterface
{
    private const PIDE_PRODUCTO = '¿Qué producto busco? Escribe su nombre.';

    private const PIDE_CLIENTE = '¿De qué cliente? Escribe su nombre.';

    private const PUEDE_VER_PRODUCTOS = ['productos.ver', 'almacen.ver', 'lista-de-precios.ver', 'ventas.crear'];

    /** Lo que se puede preguntar y el permiso que pide (basta uno). */
    private const PREGUNTAS = [
        'Ventas de hoy' => ['ventas.ver'],
        'Ventas de este mes' => ['ventas.ver'],
        'Lo más vendido' => ['ventas.ver'],
        '¿Qué compró un cliente?' => ['ventas.ver'],
        '¿Cuánto gané hoy?' => ['ganancias.ver'],
        '¿Cuánto gané este mes?' => ['ganancias.ver'],
        '¿Cuánto hay en caja?' => ['caja.ver'],
        '¿Quién me debe?' => ['cuentas-por-cobrar.ver'],
        '¿A quién le debo?' => ['cuentas-por-pagar.ver'],
        'Deudas vencidas' => ['cuentas-por-pagar.ver'],
        'Compras de hoy' => ['compras.ver'],
        'Compras por recibir' => ['compras.ver'],
        'Productos sin stock' => self::PUEDE_VER_PRODUCTOS,
        'Precio de un producto' => self::PUEDE_VER_PRODUCTOS,
        'Boletas pendientes con SUNAT' => ['comprobantes.ver'],
    ];

    /** Qué se sugiere primero en cada pantalla. */
    private const POR_PANTALLA = [
        'ventas' => ['Ventas de hoy', 'Lo más vendido', '¿Qué compró un cliente?', 'Hacer una venta', 'Vender fiado'],
        'compras' => ['Compras de hoy', 'Compras por recibir', 'Registrar una compra', 'Pagar una compra con varios métodos', 'Devolverle mercadería al proveedor'],
        'recepcion-de-compras' => ['Compras por recibir', 'Recibir una compra que llega después', 'Si el proveedor no trae todo'],
        'productos' => ['Precio de un producto', 'Productos sin stock', 'Lo más vendido', 'Crear un producto'],
        'almacen' => ['Productos sin stock', 'Precio de un producto', 'Compras por recibir'],
        'kardex' => ['Precio de un producto', 'Productos sin stock'],
        'lista-de-precios' => ['Precio de un producto', 'Lo más vendido'],
        'caja' => ['¿Cuánto hay en caja?', 'Ventas de hoy', 'Abrir la caja', 'Cerrar la caja'],
        'cuentas-por-cobrar' => ['¿Quién me debe?', '¿Qué compró un cliente?', 'Cobrarle a un cliente', 'Vender fiado'],
        'clientes' => ['¿Quién me debe?', '¿Qué compró un cliente?', 'Cobrarle a un cliente'],
        'estado-de-cuenta' => ['¿Quién me debe?', '¿Qué compró un cliente?', 'Cobrarle a un cliente'],
        'cuentas-por-pagar' => ['¿A quién le debo?', 'Deudas vencidas', 'Pagarle a un proveedor'],
        'proveedores' => ['¿A quién le debo?', 'Compras por recibir', 'Registrar un proveedor'],
        'ganancias' => ['¿Cuánto gané hoy?', '¿Cuánto gané este mes?', 'Lo más vendido'],
        'comprobantes' => ['Boletas pendientes con SUNAT', 'Ventas de hoy', 'Hacer una venta'],
    ];

    private const GENERALES = ['Ventas de hoy', '¿Cuánto hay en caja?', '¿Quién me debe?', 'Productos sin stock'];

    /** Palabras que no dicen qué buscar: lo que queda es el nombre. */
    private const RELLENO = [
        'a', 'al', 'algo', 'ano', 'ayer', 'buscar', 'busca', 'busco', 'cliente', 'clientes', 'cobrar', 'como', 'compra',
        'compras', 'compro', 'cual', 'cuales', 'cuanto', 'cuanta', 'cuantos', 'cuantas', 'cuesta', 'cuestan', 'da', 'dame',
        'datos', 'de', 'debe', 'deben', 'del', 'deuda', 'deudas', 'dime', 'el', 'en', 'es', 'esta', 'este', 'fiado', 'hay',
        'hoy', 'la', 'las', 'le', 'llevo', 'lo', 'los', 'me', 'mes', 'mi', 'muestrame', 'numero', 'pasada', 'pasado', 'por',
        'precio', 'precios', 'producto', 'productos', 'que', 'queda', 'quedan', 'quien', 'quiero', 'saber', 'se', 'semana',
        'stock', 'su', 'sus', 'telefono', 'tengo', 'tiene', 'un', 'una', 'vale', 'valen', 'ver', 'y',
    ];

    public function __construct(
        private readonly ReporteRepositoryInterface $reportes,
        private readonly CuentaServiceInterface $cuentas,
        private readonly CajaServiceInterface $cajas,
    ) {}

    public function responder(User $usuario, string $pregunta, string $anterior, string $pantalla): array
    {
        $q = self::normalizar($pregunta);

        if ($q === '') {
            return $this->saludo($usuario, $pantalla);
        }

        foreach ($this->guias($usuario) as $guia) {
            if (self::normalizar($guia['titulo']) === $q) {
                return $this->guia($guia);
            }
        }

        if (preg_match('/^(hola|holi|buenas|buenos dias|buenas tardes|buenas noches|hey|que tal)\b/', $q) && str_word_count($q) <= 4) {
            return $this->saludo($usuario, $pantalla);
        }
        if (preg_match('/^(muchas )?(gracias|genial|perfecto|ok|listo)\b/', $q) && str_word_count($q) <= 4) {
            return $this->respuesta('¡De nada! Si necesitas algo más, aquí estoy.');
        }
        if ($this->hay($q, ['que puedes hacer', 'que sabes', 'que haces', 'para que sirves', 'ayuda'])) {
            return $this->capacidades($usuario);
        }
        if (in_array($q, ['como se hace', 'guias', 'manuales', 'tutoriales'], true)) {
            return $this->listaDeGuias($usuario);
        }

        $pideGuia = preg_match('/\b(como|pasos|ensename|explicame)\b/', $q)
            || preg_match('/^(crear|abrir|cerrar|registrar|hacer|cobrarle|pagarle|agregar|devolver|recibir|vender)\b/', $q);
        $guia = $this->guiaPara($usuario, $q);
        if ($pideGuia && $guia !== null) {
            return $this->guia($guia);
        }

        $datos = $this->datos($usuario, $q);
        if ($datos !== null) {
            return $datos;
        }

        // La respuesta a algo que se acaba de preguntar: el nombre que faltaba.
        if ($anterior === self::PIDE_PRODUCTO) {
            return $this->productos($usuario, $q);
        }
        if ($anterior === self::PIDE_CLIENTE) {
            return $this->comprasDeCliente($usuario, $q);
        }

        if ($guia !== null) {
            return $this->guia($guia);
        }

        // Un par de palabras sueltas: quizá es el nombre de un producto.
        if (str_word_count($q) <= 3 && $usuario->puede(...self::PUEDE_VER_PRODUCTOS)) {
            $hallados = $this->buscarProductos($q);
            if ($hallados->isNotEmpty()) {
                return $this->fichas($hallados);
            }
        }

        return $this->respuesta(
            'No te entendí. Prueba con una de estas, o escribe por ejemplo **precio del arroz**.',
            $this->sugerencias($usuario, $pantalla),
        );
    }

    /** Las preguntas sobre los datos de la bodega; null si no es ninguna. */
    private function datos(User $usuario, string $q): ?array
    {
        if ($this->hay($q, ['alerta', 'avisos', 'que hay pendiente'])) {
            return $this->alertas($usuario);
        }
        if ($this->hay($q, ['sunat', 'boletas pendientes', 'facturas pendientes'])) {
            return $this->sunat($usuario);
        }
        if ($this->hay($q, ['por recibir', 'por llegar', 'falta llegar', 'no ha llegado'])) {
            return $this->porRecibir($usuario);
        }
        if ($this->hay($q, ['sin stock', 'agotad', 'se acab', 'no tengo stock'])) {
            return $this->sinStock($usuario);
        }
        if ($this->hay($q, ['mas vendido', 'se vende mas', 'vendo mas'])) {
            return $this->masVendidos($usuario, $q);
        }
        if ($this->hay($q, ['ganancia', 'gane', 'ganado', 'ganando', 'utilidad'])) {
            return $this->ganancias($usuario, $q);
        }
        if ($this->hay($q, ['vencid'])) {
            return $this->vencidas($usuario);
        }
        if (preg_match('/\b(debo|debemos|por pagar)\b/', $q)) {
            return $this->pendientes($usuario, TipoAbono::Pago);
        }
        if (preg_match('/\b(debe|deben|deuda|deudas|por cobrar|fiados?|morosos)\b/', $q)) {
            return $this->pendientes($usuario, TipoAbono::Cobro, $this->termino($q));
        }
        if (preg_match('/\b(que compro|que llevo|compras de)\b/', $q) && ! $this->hay($q, ['compras de hoy', 'compras de ayer', 'compras de este', 'compras de esta', 'compras de la', 'compras del'])) {
            return $this->comprasDeCliente($usuario, $this->termino($q), $q);
        }
        if (preg_match('/\b(caja|efectivo)\b/', $q)) {
            return $this->caja($usuario);
        }
        if (preg_match('/\b(compras?|compre|comprado|gaste)\b/', $q)) {
            return $this->compras($usuario, $q);
        }
        if (preg_match('/\b(ventas?|vendi|vendimos|vendido)\b/', $q)) {
            return $this->ventas($usuario, $q);
        }
        if ($this->hay($q, ['precio', 'stock', 'cuanto hay', 'cuanto queda', 'producto', 'cuesta', 'cuanto esta'])) {
            return $this->productos($usuario, $this->termino($q));
        }

        return null;
    }

    private function saludo(User $usuario, string $pantalla): array
    {
        $nombre = Str::of($usuario->name)->before(' ');

        return $this->respuesta(
            "¡Hola, {$nombre}! Te explico cómo se hace cada cosa y te digo cómo va tu bodega. Toca una pregunta o escríbeme.",
            $this->sugerencias($usuario, $pantalla),
        );
    }

    private function capacidades(User $usuario): array
    {
        $ejemplos = [
            'ventas.ver' => '**Ventas**: «ventas de hoy», «ventas del mes pasado», «lo más vendido», «qué compró Rosa».',
            'ganancias.ver' => '**Ganancias**: «cuánto gané esta semana».',
            'caja.ver' => '**Caja**: «cuánto hay en caja».',
            'cuentas-por-cobrar.ver' => '**Fiados**: «quién me debe», «cuánto me debe Rosa».',
            'cuentas-por-pagar.ver' => '**Lo que debes**: «a quién le debo», «deudas vencidas».',
            'compras.ver' => '**Compras**: «compras de hoy», «compras por recibir».',
            'productos.ver' => '**Productos**: «precio del arroz», «productos sin stock».',
            'comprobantes.ver' => '**SUNAT**: «boletas pendientes».',
        ];

        $lineas = ['Esto me puedes preguntar. Solo miro, no cambio nada:'];
        foreach ($ejemplos as $permiso => $texto) {
            if ($usuario->puede($permiso)) {
                $lineas[] = "- {$texto}";
            }
        }
        if ($this->guias($usuario) !== []) {
            $lineas[] = '- **Cómo se hace**: «cómo abro la caja», «cómo registro una compra».';
        }

        return $this->respuesta(implode("\n", $lineas), $this->sugerencias($usuario, ''));
    }

    private function listaDeGuias(User $usuario): array
    {
        $titulos = array_column($this->guias($usuario), 'titulo');

        return $titulos === []
            ? $this->respuesta('Todavía no hay guías para lo que hace tu usuario.')
            : $this->respuesta('¿Qué quieres aprender a hacer?', $titulos);
    }

    /**
     * Lo que se le sugiere preguntar, según la pantalla y lo que puede ver.
     *
     * @return string[]
     */
    private function sugerencias(User $usuario, string $pantalla): array
    {
        $guias = array_column($this->guias($usuario), 'titulo');
        $posibles = self::POR_PANTALLA[$pantalla] ?? self::GENERALES;

        $lista = array_values(array_filter($posibles, fn (string $s) => isset(self::PREGUNTAS[$s])
            ? $usuario->puede(...self::PREGUNTAS[$s])
            : in_array($s, $guias, true)));

        if (array_filter(self::PREGUNTAS, fn (array $permisos) => $usuario->puede(...$permisos)) !== []) {
            $lista[] = 'Alertas del negocio';
        }
        if ($guias !== []) {
            $lista[] = '¿Cómo se hace?';
        }
        $lista[] = '¿Qué puedes hacer?';

        return $lista;
    }

    /** Las guías de lo que esta persona puede hacer. */
    private function guias(User $usuario): array
    {
        return array_values(array_filter(
            GuiasDeUso::todas(),
            fn (array $g) => $usuario->puede($g['permiso']),
        ));
    }

    private function guiaPara(User $usuario, string $q): ?array
    {
        $mejor = null;
        $puntos = 0;
        foreach ($this->guias($usuario) as $guia) {
            $p = 0;
            foreach ($guia['claves'] as $clave) {
                if (preg_match('/\b'.preg_quote($clave, '/').'/', $q)) {
                    // Una frase dice más que una palabra suelta.
                    $p += (1 + substr_count($clave, ' ')) ** 2;
                }
            }
            if ($p > $puntos) {
                [$mejor, $puntos] = [$guia, $p];
            }
        }

        return $mejor;
    }

    private function guia(array $guia): array
    {
        $lineas = ["**{$guia['titulo']}**"];
        foreach ($guia['pasos'] as $i => $paso) {
            $lineas[] = ($i + 1).". {$paso}";
        }
        $lineas[] = $guia['final'];

        return $this->respuesta(
            implode("\n", $lineas),
            ['¿Cómo se hace?'],
            $guia['modulo'],
            $guia['muestrame'] ?? null,
        );
    }

    private function ventas(User $usuario, string $q): array
    {
        if (! $usuario->puede('ventas.ver')) {
            return $this->sinPermiso();
        }

        [$desde, $hasta, $cuando] = $this->periodo($q);
        $r = $this->reportes->ventas($desde, $hasta);
        if ($r['cantidad'] === 0) {
            return $this->respuesta("No hay ventas {$cuando}.", ['Ventas de este mes'], 'ventas');
        }

        $lineas = ["Vendiste **".self::soles($r['total'])."** {$cuando}, en {$r['cantidad']} ".($r['cantidad'] === 1 ? 'venta' : 'ventas').'.'];
        if ($usuario->puede('ganancias.ver')) {
            $lineas[] = 'Ganancia: **'.self::soles($r['ganancia']).'**';
        }
        $top = $this->reportes->ventasPorProducto($desde, $hasta, 'importe', 3);
        if ($top !== []) {
            $lineas[] = 'Lo que más salió:';
            foreach ($top as $p) {
                $lineas[] = "- {$p['producto']}: ".self::soles($p['importe']);
            }
        }

        return $this->respuesta(implode("\n", $lineas), ['Ventas de este mes', 'Lo más vendido'], 'ventas');
    }

    private function masVendidos(User $usuario, string $q): array
    {
        if (! $usuario->puede('ventas.ver')) {
            return $this->sinPermiso();
        }

        [$desde, $hasta, $cuando] = $this->periodo($q, 'mes');
        $filas = $this->reportes->ventasPorProducto($desde, $hasta, 'importe', 8);
        if ($filas === []) {
            return $this->respuesta("No hay ventas {$cuando}.", [], 'ventas');
        }

        $lineas = ["Lo más vendido {$cuando}:"];
        foreach ($filas as $i => $p) {
            $lineas[] = ($i + 1).". {$p['producto']}: **".self::soles($p['importe']).'**';
        }

        return $this->respuesta(implode("\n", $lineas), ['Productos sin stock'], 'ventas');
    }

    private function ganancias(User $usuario, string $q): array
    {
        if (! $usuario->puede('ganancias.ver')) {
            return $this->sinPermiso();
        }

        [$desde, $hasta, $cuando] = $this->periodo($q);
        $r = $this->reportes->ventas($desde, $hasta);
        if ($r['cantidad'] === 0) {
            return $this->respuesta("No hay ventas {$cuando}, así que todavía no hay ganancia.", ['¿Cuánto gané este mes?'], 'ganancias');
        }

        $lineas = ["Ganaste **".self::soles($r['ganancia'])."** {$cuando}, de ".self::soles($r['total']).' vendidos.'];
        $filas = $this->reportes->ventasPorProducto($desde, $hasta, 'ganancia', 5);
        if ($filas !== []) {
            $lineas[] = 'Lo que más te dejó:';
            foreach ($filas as $p) {
                $lineas[] = "- {$p['producto']}: ".self::soles($p['ganancia']);
            }
        }

        return $this->respuesta(implode("\n", $lineas), ['¿Cuánto gané este mes?', 'Lo más vendido'], 'ganancias');
    }

    private function compras(User $usuario, string $q): array
    {
        if (! $usuario->puede('compras.ver')) {
            return $this->sinPermiso();
        }

        [$desde, $hasta, $cuando] = $this->periodo($q);
        $compras = Compra::query()
            ->with('proveedor:id,nombre')
            ->whereNull('anulada_el')
            ->whereBetween('fecha', ["{$desde} 00:00:00", "{$hasta} 23:59:59"])
            ->latest('id')
            ->get();

        if ($compras->isEmpty()) {
            return $this->respuesta("No registraste compras {$cuando}.", ['Compras por recibir'], 'compras');
        }

        $n = $compras->count();
        $lineas = ["Compraste **".self::soles($compras->sum('total'))."** {$cuando}, en {$n} ".($n === 1 ? 'compra' : 'compras').'.'];
        foreach ($compras->take(8) as $c) {
            $lineas[] = '- '.($c->proveedor?->nombre ?? 'Sin proveedor').': '.self::soles($c->total);
        }

        return $this->respuesta(implode("\n", $lineas), ['Compras por recibir', '¿A quién le debo?'], 'compras');
    }

    private function porRecibir(User $usuario): array
    {
        if (! $usuario->puede('compras.ver')) {
            return $this->sinPermiso();
        }

        $compras = $this->comprasPorRecibir();
        if ($compras->isEmpty()) {
            return $this->respuesta('No tienes compras pendientes de recibir.', ['Compras de hoy'], 'recepcion-de-compras');
        }

        $lineas = ['Tienes **'.$compras->count().'** '.($compras->count() === 1 ? 'compra' : 'compras').' por recibir:'];
        foreach ($compras->take(10) as $c) {
            $lineas[] = '- '.($c->proveedor?->nombre ?? 'Sin proveedor').', del '.$c->fecha->format('d/m').': '.self::soles($c->total);
        }

        return $this->respuesta(implode("\n", $lineas), ['Recibir una compra que llega después', 'Si el proveedor no trae todo'], 'recepcion-de-compras');
    }

    private function comprasPorRecibir(): Collection
    {
        return Compra::query()
            ->with('proveedor:id,nombre')
            ->whereNull('anulada_el')
            ->whereNull('recibida_el')
            ->whereNotNull('por_recibir')
            ->oldest('id')
            ->get()
            ->filter(fn (Compra $c) => collect($c->por_recibir)->contains(fn (array $l) => ($l['cantidad'] ?? 0) > 0))
            ->values();
    }

    private function caja(User $usuario): array
    {
        if (! $usuario->puede('caja.ver')) {
            return $this->sinPermiso();
        }

        $caja = $this->cajas->actual($usuario);
        if ($caja === null) {
            return $this->respuesta('La caja está **cerrada**.', ['Abrir la caja', 'Ventas de hoy'], 'caja');
        }

        return $this->respuesta(
            'La caja está abierta. Deberías tener **'.self::soles($caja->esperado).'** en efectivo.',
            ['Ventas de hoy', 'Cerrar la caja'],
            'caja',
        );
    }

    private function pendientes(User $usuario, TipoAbono $tipo, string $nombre = ''): array
    {
        $cobro = $tipo === TipoAbono::Cobro;
        $modulo = $cobro ? 'cuentas-por-cobrar' : 'cuentas-por-pagar';
        if (! $usuario->puede("{$modulo}.ver")) {
            return $this->sinPermiso();
        }

        $personas = collect($this->cuentas->pendientes($tipo)['cuentas']);
        if ($nombre !== '') {
            $personas = $personas->filter(fn (array $p) => $this->coincide($nombre, $p['contacto']['nombre']))->values();
            if ($personas->isEmpty()) {
                return $this->respuesta('No encontré ningún fiado pendiente a nombre de «'.$nombre.'».', ['¿Quién me debe?'], $modulo);
            }
        }
        if ($personas->isEmpty()) {
            return $this->respuesta($cobro ? 'Nadie te debe nada. 👍' : 'No le debes nada a nadie. 👍', [], $modulo);
        }

        $total = self::soles($personas->sum('saldo'));
        $lineas = [$cobro ? "Te deben **{$total}**:" : "Debes **{$total}**:"];
        foreach ($personas->take(10) as $p) {
            $lineas[] = "- {$p['contacto']['nombre']}: ".self::soles($p['saldo']);
        }
        if ($personas->count() > 10) {
            $lineas[] = 'Y '.($personas->count() - 10).' más.';
        }

        return $this->respuesta(
            implode("\n", $lineas),
            $cobro ? ['Cobrarle a un cliente', '¿Qué compró un cliente?'] : ['Deudas vencidas', 'Pagarle a un proveedor'],
            $modulo,
        );
    }

    private function vencidas(User $usuario): array
    {
        if (! $usuario->puede('cuentas-por-pagar.ver')) {
            return $this->sinPermiso();
        }

        $deudas = $this->deudasVencidas();
        if ($deudas->isEmpty()) {
            return $this->respuesta('No tienes ninguna deuda vencida con proveedores. 👍', ['¿A quién le debo?'], 'cuentas-por-pagar');
        }

        $lineas = ['Se te pasó la fecha de pago de **'.$deudas->count().'** '.($deudas->count() === 1 ? 'deuda' : 'deudas').':'];
        foreach ($deudas->take(10) as $d) {
            $lineas[] = '- '.($d->proveedor?->nombre ?? $d->concepto).': '.self::soles($this->saldoDe($d)).', venció el '.$d->vence->format('d/m');
        }

        return $this->respuesta(implode("\n", $lineas), ['Pagarle a un proveedor'], 'cuentas-por-pagar');
    }

    private function deudasVencidas(): Collection
    {
        return Deuda::query()
            ->with(['proveedor:id,nombre', 'abonos'])
            ->whereNull('anulada_el')
            ->whereNotNull('vence')
            ->whereDate('vence', '<', today())
            ->orderBy('vence')
            ->get()
            ->filter(fn (Deuda $d) => $this->saldoDe($d) > 0.001)
            ->values();
    }

    private function saldoDe(Deuda $deuda): float
    {
        return round($deuda->monto - $deuda->abonos->whereNull('anulado_el')->sum('monto'), 2);
    }

    private function sinStock(User $usuario): array
    {
        if (! $usuario->puede(...self::PUEDE_VER_PRODUCTOS)) {
            return $this->sinPermiso();
        }

        $query = Producto::query()->where('activo', true)->where('stock', '<=', 0);
        $total = (clone $query)->count();
        if ($total === 0) {
            return $this->respuesta('Todos tus productos tienen stock. 👍', [], 'productos');
        }

        $lineas = ["Tienes **{$total}** ".($total === 1 ? 'producto' : 'productos').' sin stock:'];
        foreach ($query->orderBy('nombre')->limit(12)->pluck('nombre') as $nombre) {
            $lineas[] = "- {$nombre}";
        }
        if ($total > 12) {
            $lineas[] = 'Y '.($total - 12).' más.';
        }

        return $this->respuesta(implode("\n", $lineas), ['Registrar una compra', 'Compras por recibir'], 'productos');
    }

    private function productos(User $usuario, string $termino): array
    {
        if (! $usuario->puede(...self::PUEDE_VER_PRODUCTOS)) {
            return $this->sinPermiso();
        }
        if (mb_strlen($termino) < 2) {
            return $this->respuesta(self::PIDE_PRODUCTO);
        }

        $hallados = $this->buscarProductos($termino);

        return $hallados->isEmpty()
            ? $this->respuesta("No encontré ningún producto con «{$termino}». Prueba con otra palabra.", [], 'productos')
            : $this->fichas($hallados);
    }

    private function buscarProductos(string $termino): Collection
    {
        // Se compara sin tildes: "azucar" encuentra "Azúcar".
        $ids = Producto::query()->where('activo', true)->orderBy('nombre')->get(['id', 'nombre'])
            ->filter(fn (Producto $p) => $this->coincide($termino, $p->nombre))
            ->take(5)
            ->pluck('id');

        return Producto::query()->with('presentaciones')->whereKey($ids)->orderBy('nombre')->get();
    }

    private function fichas(Collection $productos): array
    {
        $lineas = [];
        foreach ($productos as $p) {
            $lineas[] = "**{$p->nombre}**";
            $lineas[] = '- Hay: '.self::cantidad($p->stock).' '.$p->unidad_base->simbolo();
            foreach ($p->presentaciones as $x) {
                if ($x->se_vende && $x->precio_venta > 0) {
                    $lineas[] = "- {$x->nombre}: ".self::soles($x->precio_venta);
                }
            }
        }

        return $this->respuesta(implode("\n", $lineas), ['Precio de un producto', 'Productos sin stock'], 'productos');
    }

    private function comprasDeCliente(User $usuario, string $nombre, string $q = ''): array
    {
        if (! $usuario->puede('ventas.ver')) {
            return $this->sinPermiso();
        }
        if (mb_strlen($nombre) < 2) {
            return $this->respuesta(self::PIDE_CLIENTE);
        }

        $clientes = Contacto::query()->where('tipo', TipoContacto::Cliente)->orderBy('nombre')->get(['id', 'nombre'])
            ->filter(fn (Contacto $c) => $this->coincide($nombre, $c->nombre))
            ->values();

        if ($clientes->isEmpty()) {
            return $this->respuesta("No encontré ningún cliente con «{$nombre}».", ['¿Qué compró un cliente?'], 'clientes');
        }
        if ($clientes->count() > 1) {
            return $this->respuesta(
                'Hay varios. ¿Cuál es?',
                $clientes->take(6)->map(fn (Contacto $c) => "Qué compró {$c->nombre}")->all(),
            );
        }

        $cliente = $clientes->first();
        $ventas = Venta::query()->with('lineas.producto:id,nombre')
            ->where('cliente_id', $cliente->id)
            ->whereNull('anulada_el');

        $cuando = '';
        if (preg_match('/\b(hoy|ayer|semana|mes)\b/', $q)) {
            [$desde, $hasta, $cuando] = $this->periodo($q);
            $ventas->whereBetween('fecha', ["{$desde} 00:00:00", "{$hasta} 23:59:59"]);
        }

        $ventas = $ventas->latest('id')->limit(5)->get();
        if ($ventas->isEmpty()) {
            return $this->respuesta($cuando === ''
                ? "{$cliente->nombre} todavía no tiene compras."
                : "{$cliente->nombre} no compró nada {$cuando}.", [], 'ventas');
        }

        $lineas = [$cuando === '' ? "Lo último que compró **{$cliente->nombre}**:" : "Lo que compró **{$cliente->nombre}** {$cuando}:"];
        foreach ($ventas as $v) {
            $lineas[] = "**{$v->fecha->format('d/m')}** · ".self::soles($v->total).' · '.$v->medio_pago_nombre;
            foreach ($v->lineas as $l) {
                $lineas[] = '- '.($l->producto?->nombre ?? 'Producto');
            }
        }

        return $this->respuesta(implode("\n", $lineas), ['¿Quién me debe?'], 'ventas');
    }

    private function sunat(User $usuario): array
    {
        if (! $usuario->puede('comprobantes.ver')) {
            return $this->sinPermiso();
        }

        $pendientes = $this->comprobantesPendientes();
        if ($pendientes->isEmpty()) {
            return $this->respuesta('Todo al día con SUNAT. 👍', [], 'comprobantes');
        }

        $lineas = ['Hay **'.$pendientes->count().'** sin aceptar por SUNAT:'];
        foreach ($pendientes->take(10) as $c) {
            $lineas[] = '- '.$c->numeroCompleto().': '.self::soles($c->total).' ('.$c->estado->value.')';
        }

        return $this->respuesta(implode("\n", $lineas), [], 'comprobantes');
    }

    private function comprobantesPendientes(): Collection
    {
        return Comprobante::query()
            ->whereIn('estado', [EstadoSunat::Pendiente, EstadoSunat::Error, EstadoSunat::Rechazado])
            ->latest('id')
            ->get(['id', 'empresa_id', 'serie', 'numero', 'total', 'estado']);
    }

    private function alertas(User $usuario): array
    {
        $lineas = [];

        if ($usuario->puede('caja.ver') && $this->cajas->actual($usuario) === null) {
            $lineas[] = '- La caja está cerrada.';
        }
        if ($usuario->puede(...self::PUEDE_VER_PRODUCTOS)) {
            $n = Producto::query()->where('activo', true)->where('stock', '<=', 0)->count();
            if ($n > 0) {
                $lineas[] = "- **{$n}** ".($n === 1 ? 'producto' : 'productos').' sin stock.';
            }
        }
        if ($usuario->puede('compras.ver')) {
            $n = $this->comprasPorRecibir()->count();
            if ($n > 0) {
                $lineas[] = "- **{$n}** ".($n === 1 ? 'compra' : 'compras').' por recibir.';
            }
        }
        if ($usuario->puede('cuentas-por-cobrar.ver')) {
            $total = $this->cuentas->pendientes(TipoAbono::Cobro)['total'];
            if ($total > 0) {
                $lineas[] = '- Te deben **'.self::soles($total).'** de fiados.';
            }
        }
        if ($usuario->puede('cuentas-por-pagar.ver')) {
            $n = $this->deudasVencidas()->count();
            if ($n > 0) {
                $lineas[] = "- **{$n}** ".($n === 1 ? 'deuda vencida' : 'deudas vencidas').' con proveedores.';
            }
        }
        if ($usuario->puede('comprobantes.ver')) {
            $n = $this->comprobantesPendientes()->count();
            if ($n > 0) {
                $lineas[] = "- **{$n}** ".($n === 1 ? 'comprobante' : 'comprobantes').' sin aceptar por SUNAT.';
            }
        }

        return $lineas === []
            ? $this->respuesta('No hay nada pendiente: todo en orden. 👍')
            : $this->respuesta("Esto tienes pendiente:\n".implode("\n", $lineas), ['Productos sin stock', 'Compras por recibir', '¿Quién me debe?']);
    }

    private function sinPermiso(): array
    {
        return $this->respuesta('Tu usuario no tiene permiso para ver eso. Pídeselo al dueño de la bodega.');
    }

    /** @return array{string, string, string} desde, hasta y cómo se dice */
    private function periodo(string $q, string $porDefecto = 'hoy'): array
    {
        $hoy = today();
        $clave = match (true) {
            str_contains($q, 'ayer') => 'ayer',
            str_contains($q, 'semana pasada') => 'semana pasada',
            str_contains($q, 'semana') => 'semana',
            str_contains($q, 'mes pasado') => 'mes pasado',
            (bool) preg_match('/\bmes\b/', $q) => 'mes',
            str_contains($q, 'hoy') => 'hoy',
            default => $porDefecto,
        };

        [$desde, $hasta, $cuando] = match ($clave) {
            'ayer' => [$hoy->copy()->subDay(), $hoy->copy()->subDay(), 'ayer'],
            'semana' => [$hoy->copy()->startOfWeek(), $hoy, 'esta semana'],
            'semana pasada' => [$hoy->copy()->subWeek()->startOfWeek(), $hoy->copy()->subWeek()->endOfWeek(), 'la semana pasada'],
            'mes' => [$hoy->copy()->startOfMonth(), $hoy, 'este mes'],
            'mes pasado' => [$hoy->copy()->subMonthNoOverflow()->startOfMonth(), $hoy->copy()->subMonthNoOverflow()->endOfMonth(), 'el mes pasado'],
            default => [$hoy, $hoy, 'hoy'],
        };

        return [$desde->toDateString(), $hasta->toDateString(), $cuando];
    }

    /** Lo que queda de la pregunta sin el relleno: el nombre a buscar. */
    private function termino(string $q): string
    {
        return collect(explode(' ', $q))
            ->reject(fn (string $p) => $p === '' || in_array($p, self::RELLENO, true))
            ->implode(' ');
    }

    private function coincide(string $buscado, string $nombre): bool
    {
        $donde = self::normalizar($nombre);

        return collect(explode(' ', $buscado))->every(fn (string $p) => str_contains($donde, $p));
    }

    private function hay(string $q, array $frases): bool
    {
        return Str::contains($q, $frases);
    }

    private function respuesta(string $texto, array $sugerencias = [], ?string $ir = null, ?string $muestrame = null): array
    {
        return compact('texto', 'sugerencias', 'ir', 'muestrame');
    }

    /** «¿Cuánto debe Rosa?» → «cuanto debe rosa». */
    private static function normalizar(string $texto): string
    {
        return (string) Str::of($texto)->lower()->ascii()->replaceMatches('/[^a-z0-9 ]+/', ' ')->squish();
    }

    private static function soles(float|int $monto): string
    {
        return 'S/ '.number_format($monto, 2);
    }

    private static function cantidad(float $n): string
    {
        return $n == floor($n) ? number_format($n) : rtrim(number_format($n, 3), '0');
    }
}
