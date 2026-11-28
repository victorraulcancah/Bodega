import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// Una conexión de texto en los dos sentidos; en las pruebas se imita.
abstract class CanalVivo {
  Stream<String> get mensajes;
  void enviar(String texto);
  Future<void> cerrar();
}

class _CanalWeb implements CanalVivo {
  _CanalWeb(Uri uri) : _canal = WebSocketChannel.connect(uri) {
    // Si no conecta, ya se entera quien escucha los mensajes.
    _canal.ready.catchError((_) {});
  }

  final WebSocketChannel _canal;

  @override
  Stream<String> get mensajes => _canal.stream.map((m) => m as String);

  @override
  void enviar(String texto) => _canal.sink.add(texto);

  @override
  Future<void> cerrar() => _canal.sink.close();
}

/// Lo que se avisa cuando se recupera la conexión: pudo cambiar cualquier cosa.
const reconectado = 'reconectado';

/// Escucha en vivo el canal de la bodega (Reverb, con el protocolo de Pusher):
/// así lo que hace un teléfono se ve en los demás sin recargar.
class TiempoReal {
  TiempoReal(
    this._api, {
    CanalVivo Function(Uri uri)? abrir,
    this.reintento = const Duration(seconds: 5),
    this.latido = const Duration(seconds: 45),
  }) : _abrir = abrir ?? _CanalWeb.new;

  final ApiClient _api;
  final CanalVivo Function(Uri uri) _abrir;

  /// Cuánto se espera antes de volver a intentar; se alarga si sigue fallando.
  final Duration reintento;

  /// Cada cuánto se comprueba que la conexión sigue viva.
  final Duration latido;

  void Function(String evento, Json datos)? _alAvisar;
  CanalVivo? _canal;
  StreamSubscription<String>? _escucha;
  Timer? _espera;
  Timer? _pulso;
  String _nombre = '';
  int _fallos = 0;
  int _silencios = 0;
  bool _estuvoConectado = false;

  /// Cambia al detener o reconectar: lo que llegue de antes se ignora.
  int _turno = 0;

  void iniciar(void Function(String evento, Json datos) alAvisar) {
    detener();
    _alAvisar = alAvisar;
    _conectar();
  }

  void detener() {
    _alAvisar = null;
    _estuvoConectado = false;
    _fallos = 0;
    _soltar();
  }

  void _soltar() {
    _turno++;
    _espera?.cancel();
    _pulso?.cancel();
    _escucha?.cancel();
    _canal?.cerrar();
    _espera = _pulso = null;
    _escucha = null;
    _canal = null;
  }

  Future<void> _conectar() async {
    final turno = _turno;

    try {
      final respuesta = await _api.obtener('tiempo-real');
      final datos = respuesta['data'] as Json?;
      // Sin tiempo real configurado no se insiste.
      if (turno != _turno || datos == null) return;

      final servidor = Uri.parse(_api.servidor);
      _nombre = datos['canal'] as String;
      final canal = _abrir(
        Uri(
          scheme: datos['seguro'] == true ? 'wss' : 'ws',
          host: servidor.host,
          port: datos['puerto'] as int,
          path: '/app/${datos['clave']}',
          queryParameters: const {'protocol': '7', 'client': 'bodega'},
        ),
      );
      _canal = canal;
      _silencios = 0;
      _escucha = canal.mensajes.listen(
        (mensaje) => _recibir(mensaje, turno),
        onError: (_) => _reintentar(turno),
        onDone: () => _reintentar(turno),
        cancelOnError: true,
      );
      _pulso = Timer.periodic(latido, (_) => _comprobar(turno));
    } on ApiException {
      _reintentar(turno);
    }
  }

  void _reintentar(int turno) {
    if (turno != _turno || _alAvisar == null) return;

    _soltar();
    _fallos++;
    // Hasta un minuto y medio entre intentos.
    _espera = Timer(reintento * _fallos.clamp(1, 18), _conectar);
  }

  /// Una conexión puede morirse sin avisar: si calla, se pregunta; si sigue
  /// callada, se abre otra.
  void _comprobar(int turno) {
    if (turno != _turno) return;

    _silencios++;
    if (_silencios == 1) _enviar('pusher:ping', const <String, Object>{});
    if (_silencios > 1) _reintentar(turno);
  }

  void _enviar(String evento, Object datos) =>
      _canal?.enviar(jsonEncode({'event': evento, 'data': datos}));

  Future<void> _recibir(String mensaje, int turno) async {
    if (turno != _turno) return;
    _silencios = 0;

    final Object? json;
    final Object? datos;
    try {
      json = jsonDecode(mensaje);
      final crudo = json is Json ? json['data'] : null;
      // Pusher manda los datos como texto con JSON dentro.
      datos = crudo is String ? jsonDecode(crudo) : crudo;
    } on FormatException {
      return;
    }
    if (json is! Json) return;
    final cuerpo = datos is Json ? datos : const <String, dynamic>{};

    switch (json['event']) {
      case 'pusher:connection_established':
        await _suscribir(cuerpo['socket_id'] as String, turno);
      case 'pusher:ping':
        _enviar('pusher:pong', const <String, Object>{});
      case 'pusher_internal:subscription_succeeded':
        _fallos = 0;
        if (_estuvoConectado) _alAvisar?.call(reconectado, const {});
        _estuvoConectado = true;
      case final String evento when json['channel'] == _nombre:
        _alAvisar?.call(evento, cuerpo);
    }
  }

  /// El canal es privado: el servidor firma que esta sesión puede escucharlo.
  Future<void> _suscribir(String socket, int turno) async {
    try {
      final permiso = await _api.enviar('broadcasting/auth', {
        'socket_id': socket,
        'channel_name': _nombre,
      });
      if (turno != _turno) return;
      _enviar('pusher:subscribe', {
        'channel': _nombre,
        'auth': permiso['auth'],
      });
    } on ApiException {
      _reintentar(turno);
    }
  }
}
