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
}
