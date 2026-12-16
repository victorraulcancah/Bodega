import 'package:flutter/material.dart';

/// Un paso de una guía: qué hay que hacer y a qué se le apunta.
class PasoGuia {
  final String titulo;
  final String? detalle;

  /// El [PuntoGuia] que se ilumina.
  final String punto;

  /// Se avanza tocando lo iluminado; si no, con "Siguiente".
  final bool alTocar;

  const PasoGuia(this.titulo, this.punto, {this.detalle, this.alTocar = false});
}

/// Cómo se hace una cosa en la app, paso a paso. Los textos están escritos
/// aquí: la ayuda no usa IA ni necesita internet.
class Guia {
  final String titulo;
  final IconData icono;

  /// El módulo donde se hace.
  final String modulo;

  /// Sin este permiso no se ofrece.
  final String permiso;

  /// Otras palabras con las que alguien la buscaría.
  final String palabras;

  /// Lo que la pantalla avisa cuando ya se hizo (`Recorrido.hecho`).
  final String alTerminar;
  final String despedida;
  final List<PasoGuia> pasos;

  const Guia({
    required this.titulo,
    required this.icono,
    required this.modulo,
    required this.permiso,
    required this.alTerminar,
    required this.despedida,
    required this.pasos,
    this.palabras = '',
  });

  bool coincide(String texto) => coincideTexto(texto, '$titulo $palabras');

  /// Si todas las palabras de [buscado] están en [contenido], sin tildes.
  static bool coincideTexto(String buscado, String contenido) {
    final donde = _sinTildes(contenido);
    return _sinTildes(buscado).split(' ').every(donde.contains);
  }

  static String _sinTildes(String texto) => texto
      .toLowerCase()
      .trim()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');
}

const guiasApp = <Guia>[
  Guia(
    titulo: 'Crear un producto',
    icono: Icons.inventory_2_outlined,
    modulo: 'productos',
    permiso: 'productos.crear',
    palabras: 'nuevo agregar articulo mercaderia registrar',
    alTerminar: 'producto-guardado',
    despedida: 'Tu producto ya está creado y lo puedes vender.',
    pasos: [
      PasoGuia(
        'Toca Acciones',
        'acciones',
        detalle: 'Es el botón verde de abajo a la derecha.',
        alTocar: true,
      ),
      PasoGuia('Toca Nuevo producto', 'accion:Nuevo producto', alTocar: true),
      PasoGuia(
        'Escribe el nombre',
        'producto-nombre',
        detalle: 'Por ejemplo: Arroz extra 5 kg',
      ),
      PasoGuia(
        'Elige la categoría',
        'producto-categoria',
        detalle:
            'Es el grupo donde va, por ejemplo Abarrotes. Si no está, la '
            'puedes crear ahí mismo.',
      ),
      PasoGuia(
        'Pon a cuánto lo vendes',
        'producto-precio',
        detalle: 'Por ejemplo: 24.90',
      ),
      PasoGuia(
        'Toca Guardar producto',
        'producto-guardar',
        detalle: 'Lo demás es opcional. Lo puedes completar después.',
        alTocar: true,
      ),
    ],
  ),
];
