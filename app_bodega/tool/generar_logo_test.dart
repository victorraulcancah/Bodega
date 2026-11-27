// Dibuja el logo (canasta) en PNG de 1024 px a partir de las mismas medidas de
// assets/logo/logo.svg. Si cambias el logo:
//   flutter test tool/generar_logo_test.dart
//   dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _fondo = Color(0xFF064E3B);
const _ambar = Color(0xFFFCD34D);
const _lado = 1024.0;

/// El dibujo en su lienzo original de 240 x 240. En [mono] sale en un solo
/// color, con las ranuras caladas (ícono temático de Android).
void _canasta(Canvas canvas, {bool mono = false}) {
  final blanco = Paint()..color = Colors.white;
  final barras = Paint()..color = mono ? Colors.white : _ambar;
  final ranura = Paint()..color = _fondo;
  if (mono) ranura.blendMode = BlendMode.clear;

  RRect caja(double x, double y, double ancho, double alto, double radio) =>
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, ancho, alto),
        Radius.circular(radio),
      );

  canvas.saveLayer(null, Paint());
  canvas.drawRRect(caja(73, 90, 24, 40, 7), barras);
  canvas.drawRRect(caja(108, 68, 24, 62, 7), barras);
  canvas.drawRRect(caja(143, 46, 24, 84, 7), barras);

  final cuerpo = Path()
    ..moveTo(58, 128)
    ..lineTo(182, 128)
    ..lineTo(169, 185)
    ..quadraticBezierTo(166, 196, 155, 196)
    ..lineTo(85, 196)
    ..quadraticBezierTo(74, 196, 71, 185)
    ..close();
  canvas.drawPath(cuerpo, blanco);
  canvas.drawRRect(caja(44, 116, 152, 22, 11), blanco);

  for (final x in [87.0, 115.0, 143.0]) {
    canvas.drawRRect(caja(x, 150, 10, 30, 5), ranura);
  }
  canvas.restore();
}

Future<void> _guardar(String nombre, void Function(Canvas) dibujar) async {
  final grabador = ui.PictureRecorder();
  dibujar(Canvas(grabador));
  final imagen = await grabador.endRecording().toImage(
    _lado.toInt(),
    _lado.toInt(),
  );
  final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
  File('assets/logo/$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
}

/// Ícono completo: fondo (con esquinas de [radio]) y la canasta.
void _completo(Canvas canvas, {double radio = 0}) {
  canvas.scale(_lado / 240);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 240, 240),
      Radius.circular(radio),
    ),
    Paint()..color = _fondo,
  );
  _canasta(canvas);
}

/// Solo la canasta, sin fondo y más chica: Android la recorta en círculo,
/// cuadrado u otra forma, y así nunca pierde las puntas.
void _frente(Canvas canvas, {bool mono = false}) {
  canvas
    ..translate(_lado / 2, _lado / 2)
    ..scale(3.6)
    ..translate(-120, -121);
  _canasta(canvas, mono: mono);
}

void main() {
  testWidgets('genera las imágenes del logo', (tester) async {
    await tester.runAsync(() async {
      // Cuadrado y sin transparencia: lo exige iOS.
      await _guardar('icono', _completo);
      await _guardar('icono_android', (c) => _completo(c, radio: 54));
      await _guardar('icono_frente', _frente);
      await _guardar('icono_mono', (c) => _frente(c, mono: true));
    });
  });
}
