/// Lee un número escrito por la persona; acepta coma o punto decimal.
double? leerNumero(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '.'));
