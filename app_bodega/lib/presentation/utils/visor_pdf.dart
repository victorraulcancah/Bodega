import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../components/components.dart';

/// Muestra un PDF para imprimirlo o compartirlo. [abrir] se puede cambiar en las
/// pruebas (el visor no corre en ellas).
class VisorPdf {
  VisorPdf._();

  static Future<void> Function(
    BuildContext context,
    Uint8List bytes,
    String nombre,
  )
  abrir = _abrir;

  static Future<void> _abrir(
    BuildContext context,
    Uint8List bytes,
    String nombre,
  ) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        body: Column(
          children: [
            AppPageHeader(
              icon: Icons.picture_as_pdf,
              title: 'Imprimir o compartir',
              subtitle: nombre,
              trailing: IconButton(
                tooltip: 'Cerrar',
                color: Colors.white,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Expanded(
              // El tamaño lo decide el servidor: ticket o A4.
              child: PdfPreview(
                build: (_) => bytes,
                pdfFileName: nombre,
                dynamicLayout: false,
                canChangePageFormat: false,
                canChangeOrientation: false,
                canDebug: false,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
