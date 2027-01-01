import 'dart:async';
import 'dart:convert';

import 'package:app_bodega/core/network/api_client.dart';
import 'package:app_bodega/data/api/tiempo_real.dart';
import 'package:app_bodega/data/repositorios.dart';
import 'package:app_bodega/main.dart';
import 'package:app_bodega/data/api/sesion_api.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

class CanalFalso implements CanalVivo {
  final entrada = StreamController<String>();
  final enviados = <Map<String, dynamic>>[];
  bool cerrado = false;

  @override
  Stream<String> get mensajes => entrada.stream;

  @override
  void enviar(String texto) =>
      enviados.add(jsonDecode(texto) as Map<String, dynamic>);

  @override
  Future<void> cerrar() async => cerrado = true;

  /// Como los manda Reverb: con los datos escritos en texto.
  void llega(String evento, [Object? datos, String? canal]) => entrada.add(
    jsonEncode({
      'event': evento,
      'data': jsonEncode(datos ?? const <String, Object>{}),
      'channel': ?canal,
    }),
  );
}

const _datos = {
  'clave': 'clave-publica',
  'puerto': 8085,
  'seguro': false,
  'canal': 'private-empresa.1',
};

void main() {
  testWidgets('se suscribe, responde al pulso y reparte los avisos', (
    tester,
  ) async {
    final servidor = ServidorFalso()..tiempoReal = _datos;
    servidor.respuestas['POST broadcasting/auth'] = (_) =>
        json({'auth': 'firma'});
    final api = ApiClient(
      almacen: AlmacenEnMemoria()..valores['token'] = 't1',
      cliente: servidor.cliente,
      servidorPorDefecto: 'http://10.0.2.2:8000/api',
    );
    await api.iniciar();

    final canales = <CanalFalso>[];
    Uri? direccion;
    final avisos = <String>[];
    final vivo = TiempoReal(
      api,
      abrir: (uri) {
        direccion = uri;
        canales.add(CanalFalso());
        return canales.last;
      },
    );
    vivo.iniciar((evento, datos) => avisos.add(evento));
    await tester.pump();

    // El mismo servidor de la API, en el puerto del tiempo real.
    expect(
      direccion.toString(),
      'ws://10.0.2.2:8085/app/clave-publica?protocol=7&client=bodega',
    );

    final canal = canales.single;
    canal.llega('pusher:connection_established', {'socket_id': '1.2'});
    await tester.pump();
    expect(servidor.hechos('POST', 'broadcasting/auth').single.cuerpo, {
      'socket_id': '1.2',
      'channel_name': 'private-empresa.1',
    });
    expect(canal.enviados.single['data'], {
      'channel': 'private-empresa.1',
      'auth': 'firma',
    });

    canal.llega('pusher_internal:subscription_succeeded');
    canal.llega('pusher:ping');
    canal.llega('stock.actualizado', {'productos': []}, 'private-empresa.1');
    // Lo de otro canal no es nuestro.
    canal.llega('stock.actualizado', {'productos': []}, 'private-empresa.2');
    canal.entrada.add('no es json');
    await tester.pump();
    expect(canal.enviados.last['event'], 'pusher:pong');
    expect(avisos, ['stock.actualizado']);

    // Se cae: vuelve a intentar y avisa que puede haber cambios.
    await canal.entrada.close();
    await tester.pump(const Duration(seconds: 6));
    expect(canales, hasLength(2));
    canales.last.llega('pusher_internal:subscription_succeeded');
    await tester.pump();
    expect(avisos.last, reconectado);

    // Si calla demasiado, primero pregunta y luego abre otra.
    await tester.pump(const Duration(seconds: 46));
    expect(canales.last.enviados.single['event'], 'pusher:ping');
    await tester.pump(const Duration(seconds: 46));
    await tester.pump(const Duration(seconds: 20));
    expect(canales.length, greaterThan(2));

    vivo.detener();
    expect(canales.last.cerrado, isTrue);
  });

  testWidgets('sin tiempo real configurado no se conecta', (tester) async {
    final servidor = ServidorFalso();
    final api = ApiClient(
      almacen: AlmacenEnMemoria(),
      cliente: servidor.cliente,
      servidorPorDefecto: direccion,
    );
    var intentos = 0;
    final vivo = TiempoReal(
      api,
      abrir: (_) {
        intentos++;
        return CanalFalso();
      },
    );
    vivo.iniciar((_, _) {});
    await tester.pump(const Duration(minutes: 2));

    expect(intentos, 0);
    vivo.detener();
  });

  testWidgets('lo vendido en otro teléfono aparece solo', (tester) async {
    final servidor = ServidorFalso()..tiempoReal = _datos;
    servidor.respuestas['POST broadcasting/auth'] = (_) =>
        json({'auth': 'firma'});
    final almacen = AlmacenEnMemoria()..valores['token'] = 't1';
    final api = ApiClient(
      almacen: almacen,
      cliente: servidor.cliente,
      servidorPorDefecto: direccion,
    );
    final canal = CanalFalso();
    // Un teléfono: con la barra de abajo.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MyApp(
        sesion: SesionApi(api),
        crearRepositorios: () =>
            Repositorios.api(api, vivo: TiempoReal(api, abrir: (_) => canal)),
      ),
    );
    await tester.pumpAndSettle();
    canal.llega('pusher:connection_established', {'socket_id': '1.2'});
    await tester.pumpAndSettle();

    final antes = servidor.hechos('GET', 'ventas').length;
    // Otro vendió: cambió el stock de un producto. Dos ventas casi juntas.
    servidor.productos.first['stock'] = 100;
    for (var venta = 0; venta < 2; venta++) {
      canal.llega('stock.actualizado', {
        'productos': [
          {'id': 1, 'stock': 100},
        ],
      }, 'private-empresa.1');
    }
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // Se recarga una sola vez.
    expect(servidor.hechos('GET', 'productos/1'), hasLength(1));
    expect(servidor.hechos('GET', 'ventas').length, antes + 1);
    await irA(tester, 'Almacén');
    expect(find.textContaining('2 × Saco 50 kg'), findsOneWidget);

    // Se cierra la sesión para no dejar temporizadores.
    await tester.pumpWidget(const SizedBox());
  });
}
