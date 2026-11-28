import 'package:app_bodega/core/network/api_client.dart';
import 'package:app_bodega/core/network/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/servidor_falso.dart';

void main() {
  late ServidorFalso servidor;
  late AlmacenEnMemoria almacen;
  late ApiClient api;
  late List<ApiException> perdidas;

  Future<void> preparar({String token = 'vencido'}) async {
    servidor = ServidorFalso();
    almacen = AlmacenEnMemoria()..valores['token'] = token;
    api = ApiClient(
      almacen: almacen,
      cliente: servidor.cliente,
      servidorPorDefecto: direccion,
    );
    perdidas = [];
    api.alPerderSesion = perdidas.add;
    await api.iniciar();
  }

  /// El token "vencido" ya no sirve para pedir productos.
  void exigirTokenNuevo() => servidor.respuestas['GET productos'] = (p) =>
      p.token == 'vencido'
      ? json({'message': 'Unauthenticated.'}, 401)
      : json({'data': <Object>[]});

  Matcher falla(String mensaje) =>
      throwsA(isA<ApiException>().having((e) => e.mensaje, 'mensaje', mensaje));

  test('renueva el token una sola vez y reintenta', () async {
    await preparar();
    exigirTokenNuevo();

    await Future.wait([api.obtener('productos'), api.obtener('productos')]);

    expect(servidor.hechos('POST', 'auth/refresh'), hasLength(1));
    expect(almacen.valores['token'], 't2');
    expect(servidor.pedidos.last.token, 't2');
    expect(perdidas, isEmpty);
  });

  test('si no se puede renovar, se pierde la sesión', () async {
    await preparar();
    exigirTokenNuevo();
    servidor.respuestas['POST auth/refresh'] = (_) =>
        json({'message': 'La sesión terminó.'}, 401);

    await expectLater(
      api.obtener('productos'),
      falla('Tu sesión terminó. Ingresa de nuevo.'),
    );

    expect(almacen.valores, isNot(contains('token')));
    expect(perdidas, hasLength(1));
  });

  test('el alquiler vencido cierra la sesión; un permiso negado no', () async {
    await preparar(token: 't1');
    servidor.respuestas['GET roles'] = (_) =>
        json({'message': 'No tienes permiso para esta acción.'}, 403);
    servidor.respuestas['GET ventas'] = (_) => json({
      'message': 'El alquiler venció.',
      'codigo': 'suscripcion_vencida',
    }, 403);

    await expectLater(
      api.obtener('roles'),
      falla('No tienes permiso para esta acción.'),
    );
    expect(api.tieneToken, isTrue);

    await expectLater(api.obtener('ventas'), falla('El alquiler venció.'));
    expect(api.tieneToken, isFalse);
    expect(perdidas.single.codigo, 'suscripcion_vencida');
  });

  test('muestra el primer error de validación y avisa si no hay red', () async {
    await preparar(token: 't1');
    servidor.respuestas['POST ventas'] = (_) =>
        invalido('recibido', 'Faltan S/ 2.00.');
    await expectLater(api.enviar('ventas', {}), falla('Faltan S/ 2.00.'));

    final sinRed = ApiClient(
      almacen: almacen,
      cliente: MockClient((_) => throw http.ClientException('sin red')),
      servidorPorDefecto: direccion,
    );
    await expectLater(
      sinRed.obtener('productos'),
      throwsA(
        isA<ApiException>().having((e) => e.sinConexion, 'sinConexion', true),
      ),
    );
  });

  test('una página que no es la API se explica', () async {
    await preparar(token: 't1');
    servidor.respuestas['GET productos'] = (_) =>
        http.Response('<html>otra cosa</html>', 200);

    await expectLater(
      api.obtener('productos'),
      falla('El servidor no respondió como se esperaba. Revisa la dirección.'),
    );
  });

  test('cambiar de servidor no lleva el token al nuevo', () async {
    await preparar(token: 't1');

    await api.cambiarServidor(direccion);
    expect(api.tieneToken, isTrue);

    await api.cambiarServidor('192.168.1.10:8000/');
    expect(api.servidor, 'http://192.168.1.10:8000/api');
    expect(api.tieneToken, isFalse);
    expect(almacen.valores['servidor'], 'http://192.168.1.10:8000/api');

    expect(
      () => ApiClient.normalizarServidor('ftp://x'),
      throwsA(isA<ApiException>()),
    );
    expect(
      ApiClient.normalizarServidor('https://mitienda.com/api'),
      'https://mitienda.com/api',
    );
  });
}
