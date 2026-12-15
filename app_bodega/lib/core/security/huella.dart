import 'package:local_auth/local_auth.dart';

/// La huella (o el rostro) del teléfono.
abstract class Huella {
  /// El teléfono puede pedirla: tiene el lector y una huella registrada.
  Future<bool> get disponible;

  /// true si quien la pone es quien tiene registrada; false si cancela o falla.
  Future<bool> verificar(String motivo);
}

class HuellaDelSistema implements Huella {
  final _auth = LocalAuthentication();

  @override
  Future<bool> get disponible async {
    try {
      return await _auth.canCheckBiometrics &&
          (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> verificar(String motivo) async {
    try {
      // Solo biometría: sin el PIN del teléfono como salida.
      return await _auth.authenticate(
        localizedReason: motivo,
        biometricOnly: true,
      );
    } catch (_) {
      return false;
    }
  }
}
