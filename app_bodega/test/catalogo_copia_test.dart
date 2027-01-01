import 'package:app_bodega/core/network/api_client.dart';
import 'package:app_bodega/data/api/catalogo_api.dart';
import 'package:app_bodega/domain/repositories/copia_catalogo.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

class _EnMemoria implements CopiaCatalogo {
  String? texto;

  @override
  Future<String?> leer() async => texto;

  @override
  Future<void> guardar(String nuevo) async => texto = nuevo;

  @override
  Future<void> borrar() async => texto = null;
}

Map<String, dynamic> _producto(int id, String nombre, {num stock = 10}) => {
  'id': id,
  'nombre': nombre,
  'unidad_base': 'unidad',
  'tipo_igv': 'gravado',
  'stock': stock,
  'costo_promedio': null,
  'categoria': {'id': 1, 'nombre': 'Abarrotes'},
  'presentaciones': <Object>[],
};

void main() {
  late ServidorFalso servidor;
  late ApiClient api;

  /// Lo que hay en el servidor y lo que dirá que cambió.
  late List<Map<String, dynamic>> todos;
  late List<Map<String, dynamic>> cambiados;

  /// Lo pedido en cada vuelta: null es "todo".
  final pedidos = <String?>[];

  /// El servidor PHP no manda la hora ni cuántos hay.
  var daLaHora = true;

  setUp(() async {
    pedidos.clear();
    daLaHora = true;
    todos = [_producto(1, 'Arroz'), _producto(2, 'Galleta')];
    cambiados = [];
    servidor = ServidorFalso();
    servidor.respuestas['GET productos'] = (p) {
      final desde = p.consulta['desde'];
      pedidos.add(desde);
      return json({
        'data': desde == null ? todos : cambiados,
        'meta': {'last_page': 1},
        if (daLaHora) ...{
          'ahora': 'hora ${pedidos.length}',
          'activos': todos.length,
        },
      });
    };
    api = ApiClient(
      almacen: AlmacenEnMemoria()..valores['token'] = 't1',
      cliente: servidor.cliente,
      servidorPorDefecto: direccion,
    );
    await api.iniciar();
  });

  CatalogoApi catalogo(_EnMemoria copia, {String dueno = '1|'}) =>
      CatalogoApi(api, copia: copia)..dueno = dueno;

  List<String> nombres(CatalogoApi c) => [
    for (final p in c.productos) p.nombre,
  ];

  test('después de la primera vez pide solo lo que cambió', () async {
    final c = catalogo(_EnMemoria());
    await c.cargar();

    todos = [todos[0], _producto(2, 'Galleta', stock: 7)];
    cambiados = [todos[1]];
    await c.cargar();

    expect(pedidos, [null, 'hora 1']);
    expect(c.productos.map((p) => p.stock), [10, 7]);
  });

  test('si se eliminó alguno lo nota y pide todo', () async {
    final c = catalogo(_EnMemoria());
    await c.cargar();

    todos = [todos[1]];
    await c.cargar();

    expect(pedidos, [null, 'hora 1', null]);
    expect(nombres(c), ['Galleta']);
  });

  test('al volver a abrir parte de lo guardado en el teléfono', () async {
    final copia = _EnMemoria();
    await catalogo(copia).cargar();

    todos = [...todos, _producto(3, 'Aceite')];
    cambiados = [todos.last];
    final otraVez = catalogo(copia);
    await otraVez.cargar();

    expect(pedidos, [null, 'hora 1']);
    expect(nombres(otraVez), ['Aceite', 'Arroz', 'Galleta']);
  });

  test('lo guardado por otro usuario o dañado no se usa', () async {
    final copia = _EnMemoria();
    await catalogo(copia).cargar();

    await catalogo(copia, dueno: '2|').cargar();
    copia.texto = 'basura';
    await catalogo(copia).cargar();

    expect(pedidos, [null, null, null]);
  });

  test('con el servidor de antes sigue pidiendo todo', () async {
    daLaHora = false;
    final copia = _EnMemoria();
    final c = catalogo(copia);
    await c.cargar();
    await c.cargar();

    expect(pedidos, [null, null]);
    expect(copia.texto, isNull);
  });
}
