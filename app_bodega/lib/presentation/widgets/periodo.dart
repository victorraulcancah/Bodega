import 'package:flutter/material.dart';

/// Los rangos que se piden en los listados y reportes.
enum Periodo {
  hoy('Hoy'),
  semana('7 días'),
  mes('Este mes');

  const Periodo(this.nombre);

  final String nombre;

  DateTime get hasta {
    final ahora = DateTime.now();
    return DateTime(ahora.year, ahora.month, ahora.day);
  }

  DateTime get desde {
    final fin = hasta;
    return switch (this) {
      Periodo.hoy => fin,
      Periodo.semana => DateTime(fin.year, fin.month, fin.day - 6),
      Periodo.mes => DateTime(fin.year, fin.month),
    };
  }
}

class ElegirPeriodo extends StatelessWidget {
  final Periodo valor;
  final ValueChanged<Periodo> onCambio;

  const ElegirPeriodo({super.key, required this.valor, required this.onCambio});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final periodo in Periodo.values)
        ChoiceChip(
          label: Text(periodo.nombre),
          selected: valor == periodo,
          onSelected: (_) => onCambio(periodo),
        ),
    ],
  );
}
