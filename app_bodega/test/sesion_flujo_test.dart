import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/servidor_falso.dart';

void main() {
  Future<void> ingresar(WidgetTester tester, String clave) async {
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'ana@bodega.test',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-clave')),
        matching: find.byType(TextField),
      ),
      clave,
    );
    await tocar(tester, find.text('Ingresar'));
  }

  testWidgets('ingresar guarda el token y abre la app', (tester) async {
    final servidor = ServidorFalso();
    final almacen = await abrirApp(tester, servidor, conSesion: false);

    await ingresar(tester, 'equivocada');
    expect(
      find.text('El correo o la contraseña no son correctos.'),
      findsOneWidget,
    );

    await ingresar(tester, 'secreta123');
    expect(find.text('Ventas de hoy'), findsOneWidget);
    expect(almacen.valores['token'], 't1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('el administrador de la plataforma usa el panel web', (
    tester,
  ) async {
    final servidor = ServidorFalso(rol: 'superadmin');
    final almacen = await abrirApp(tester, servidor, conSesion: false);

    await ingresar(tester, 'secreta123');

    expect(find.textContaining('usa el panel web'), findsOneWidget);
    expect(almacen.valores, isNot(contains('token')));
    expect(servidor.hechos('POST', 'auth/logout'), hasLength(1));
  });

  testWidgets('al vencer el alquiler vuelve a la entrada', (tester) async {
    final servidor = ServidorFalso();
    await abrirApp(tester, servidor);
    servidor.respuestas['GET ventas'] = (_) => json({
      'message': 'El alquiler venció.',
      'codigo': 'suscripcion_vencida',
    }, 403);

    await irA(tester, 'Ventas');
    await tester.fling(
      find.byType(RefreshIndicator).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('El alquiler venció.'), findsOneWidget);
    expect(find.text('Ingresar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin conexión se puede reintentar sin perder la sesión', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    servidor.respuestas['GET auth/me'] = (_) => json({'message': 'caído'}, 500);
    final almacen = await abrirApp(tester, servidor);

    expect(find.text('Sin conexión'), findsOneWidget);
    expect(almacen.valores['token'], 't1');

    servidor.respuestas.clear();
    await tocar(tester, find.text('Reintentar'));
    expect(find.text('Ventas de hoy'), findsOneWidget);
  });

  testWidgets('desde el perfil se cambia el nombre y se cierra sesión', (
    tester,
  ) async {
    final servidor = ServidorFalso(rol: 'vendedor');
    final almacen = await abrirApp(tester, servidor);
    await irA(tester, 'Perfil');
    expect(find.text('Bodega de prueba'), findsOneWidget);

    await tocar(tester, find.text('Cambiar nombre'));
    await tester.enterText(find.byKey(const Key('perfil-nombre')), 'Ana María');
    await tocar(tester, find.text('Guardar'));
    await tester.scrollUntilVisible(find.text('Ana María'), -200);
    expect(find.text('Ana María'), findsOneWidget);
    // Se espera a que el aviso deje libre el botón.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tocar(tester, find.text('Cerrar sesión'));
    await tocar(tester, find.text('Salir'));

    expect(find.text('Ingresar'), findsOneWidget);
    expect(almacen.valores, isNot(contains('token')));
    expect(tester.takeException(), isNull);
  });

  Future<void> marcarRecordarme(WidgetTester tester) =>
      tocar(tester, find.byKey(const Key('login-recordar')));

  testWidgets('con "Recordarme" se entra después con la huella', (
    tester,
  ) async {
    final servidor = ServidorFalso();
    final huella = HuellaFalsa();
    final almacen = await abrirApp(
      tester,
      servidor,
      conSesion: false,
      huella: huella,
    );
    expect(find.byKey(const Key('login-huella')), findsNothing);

    await marcarRecordarme(tester);
    await ingresar(tester, 'secreta123');
    expect(find.text('Ventas de hoy'), findsOneWidget);
    expect(almacen.valores['recordar_correo'], 'ana@bodega.test');
    expect(almacen.valores['recordar_clave'], 'secreta123');

    // Al salir, el correo ya está y la huella basta para volver.
    await tocar(tester, find.byType(CircleAvatar));
    await tocar(tester, find.text('Cerrar sesión'));
    await tocar(tester, find.text('Salir'));
    expect(find.text('ana@bodega.test'), findsOneWidget);

    await tocar(tester, find.byKey(const Key('login-huella')));
    expect(huella.pedidas, 1);
    expect(find.text('Ventas de hoy'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin "Recordarme" no se guarda nada', (tester) async {
    final almacen = await abrirApp(
      tester,
      ServidorFalso(),
      conSesion: false,
      huella: HuellaFalsa(),
    );

    await ingresar(tester, 'secreta123');

    expect(almacen.valores, isNot(contains('recordar_correo')));
    expect(almacen.valores, isNot(contains('recordar_clave')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('si se cancela la huella se queda en la entrada', (tester) async {
    final almacen = AlmacenEnMemoria()
      ..valores['recordar_correo'] = 'ana@bodega.test'
      ..valores['recordar_clave'] = 'secreta123';
    await abrirApp(
      tester,
      ServidorFalso(),
      conSesion: false,
      almacenGuardado: almacen,
      huella: HuellaFalsa(acepta: false),
    );

    await tocar(tester, find.byKey(const Key('login-huella')));

    expect(find.text('Ventas de hoy'), findsNothing);
    expect(find.byKey(const Key('login-huella')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('si la clave cambió se avisa y se borra lo guardado', (
    tester,
  ) async {
    final almacen = AlmacenEnMemoria()
      ..valores['recordar_correo'] = 'ana@bodega.test'
      ..valores['recordar_clave'] = 'la-vieja';
    await abrirApp(
      tester,
      ServidorFalso(),
      conSesion: false,
      almacenGuardado: almacen,
      huella: HuellaFalsa(),
    );

    await tocar(tester, find.byKey(const Key('login-huella')));

    expect(find.textContaining('Tu clave cambió'), findsOneWidget);
    expect(almacen.valores, isNot(contains('recordar_clave')));
    expect(find.byKey(const Key('login-huella')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin huella en el teléfono no sale el botón', (tester) async {
    final almacen = AlmacenEnMemoria()
      ..valores['recordar_correo'] = 'ana@bodega.test'
      ..valores['recordar_clave'] = 'secreta123';
    await abrirApp(
      tester,
      ServidorFalso(),
      conSesion: false,
      almacenGuardado: almacen,
      huella: HuellaFalsa(hay: false),
    );

    expect(find.byKey(const Key('login-huella')), findsNothing);
    expect(find.text('ana@bodega.test'), findsOneWidget);
  });
}
