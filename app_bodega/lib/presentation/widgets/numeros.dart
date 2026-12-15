import 'package:flutter/services.dart';

/// Lee un número escrito por la persona; acepta coma o punto decimal.
double? leerNumero(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '.'));

/// Para DNI, RUC, teléfono: solo dígitos, hasta [largo].
List<TextInputFormatter> soloDigitos(int largo) => [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(largo),
];

/// Para dinero y cantidades: dígitos y un solo punto (la coma se vuelve punto).
const soloDecimal = <TextInputFormatter>[_Decimal()];

class _Decimal extends TextInputFormatter {
  const _Decimal();

  static final _valido = RegExp(r'^\d{0,9}(\.\d{0,3})?$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue nuevo,
  ) {
    final texto = nuevo.text.replaceAll(',', '.');
    // Lo que no es un número no llega a escribirse.
    return _valido.hasMatch(texto) ? nuevo.copyWith(text: texto) : anterior;
  }
}
