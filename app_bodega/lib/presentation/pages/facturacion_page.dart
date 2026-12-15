import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../utils/selector_archivo.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/campo_clave.dart';
import '../widgets/campo_documento.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/hoja_formulario.dart';
import '../widgets/numeros.dart';

typedef _Datos = ({ConfiguracionSunat? actual, List<Serie> series});

/// Donde el dueño sube su firma digital y pone sus datos de SUNAT.
class FacturacionPage extends StatefulWidget {
  final AppModulo modulo;
  final FacturacionRepository facturacion;

  const FacturacionPage({
    super.key,
    required this.modulo,
    required this.facturacion,
  });

  @override
  State<FacturacionPage> createState() => _FacturacionPageState();
}

class _FacturacionPageState extends State<FacturacionPage> {
  Future<_Datos> _cargar() async {
    final actual = await widget.facturacion.configuracion();
    // Las series se crean al configurar.
    final series = actual == null
        ? <Serie>[]
        : await widget.facturacion.series();
    return (actual: actual, series: series);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AppPageHeader(
        icon: widget.modulo.iconoActivo,
        title: widget.modulo.titulo,
        subtitle: 'Tu firma digital y tus datos',
      ),
      Expanded(
        child: DatosRemotos<_Datos>(
          cargar: _cargar,
          builder: (context, datos, recargar) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Estado(actual: datos.actual),
                const SizedBox(height: 16),
                _Formulario(
                  facturacion: widget.facturacion,
                  actual: datos.actual,
                  onGuardado: recargar,
                ),
                if (datos.series.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _Series(
                    facturacion: widget.facturacion,
                    series: datos.series,
                    onGuardado: recargar,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

/// Si ya se puede emitir y con qué firma.
class _Estado extends StatelessWidget {
  final ConfiguracionSunat? actual;

  const _Estado({required this.actual});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final config = actual;
    final listo = config != null && !config.certificado.vencido;

    final titulo = config == null
        ? 'Falta configurar'
        : config.certificado.vencido
        ? 'Tu certificado venció'
        : config.produccion
        ? 'Listo para emitir'
        : 'Listo en modo de pruebas';

    return AppCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          listo ? Icons.verified : Icons.warning_amber,
          color: listo ? scheme.primary : scheme.error,
        ),
        title: Text(titulo),
        subtitle: Text(
          config == null
              ? 'Sube tu firma y tus datos para emitir boletas y facturas.'
              : [
                  ?config.certificado.titular,
                  'Firma válida hasta '
                      '${DateFormat('dd/MM/yyyy').format(config.certificado.vence)}',
                ].join('\n'),
        ),
      ),
    );
  }
}

class _Formulario extends StatefulWidget {
  final FacturacionRepository facturacion;
  final ConfiguracionSunat? actual;
  final Future<void> Function() onGuardado;

  const _Formulario({
    required this.facturacion,
    required this.actual,
    required this.onGuardado,
  });

  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  ConfiguracionSunat? get _actual => widget.actual;

  late final _ruc = TextEditingController(text: _actual?.ruc);
  late final _razon = TextEditingController(text: _actual?.razonSocial);
  late final _comercial = TextEditingController(text: _actual?.nombreComercial);
  late final _direccion = TextEditingController(text: _actual?.direccion);
  late final _ubigeo = TextEditingController(text: _actual?.ubigeo);
  late final _departamento = TextEditingController(text: _actual?.departamento);
  late final _provincia = TextEditingController(text: _actual?.provincia);
  late final _distrito = TextEditingController(text: _actual?.distrito);
  late final _usuario = TextEditingController(text: _actual?.usuarioSol);
  final _clave = TextEditingController();
  late bool _produccion = _actual?.produccion ?? false;

  /// El que se va a subir.
  ArchivoElegido? _certificado;

  @override
  void dispose() {
    for (final control in [
      _ruc,
      _razon,
      _comercial,
      _direccion,
      _ubigeo,
      _departamento,
      _provincia,
      _distrito,
      _usuario,
      _clave,
    ]) {
      control.dispose();
    }
    super.dispose();
  }

  Future<void> _elegir() async {
    final archivo = await SelectorArchivo.elegir();
    if (archivo != null && mounted) setState(() => _certificado = archivo);
  }

  Future<void> _guardar() async {
    final advertencias = await widget.facturacion.guardar(
      DatosSunat(
        ruc: _ruc.text.trim(),
        razonSocial: _razon.text.trim(),
        nombreComercial: _comercial.text.trim(),
        direccion: _direccion.text.trim(),
        ubigeo: _ubigeo.text.trim(),
        departamento: _departamento.text.trim(),
        provincia: _provincia.text.trim(),
        distrito: _distrito.text.trim(),
        usuarioSol: _usuario.text.trim(),
        claveSol: _clave.text,
        produccion: _produccion,
        certificado: _certificado,
      ),
    );
    if (!mounted) return;

    // La clave y el archivo no se quedan en pantalla.
    setState(() {
      _clave.clear();
      _certificado = null;
    });
    avisar(context, 'Datos de SUNAT guardados.');
    await widget.onGuardado();

    if (advertencias.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revisa tu certificado'),
        content: Text(advertencias.join('\n\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  Widget _campo(
    String clave,
    TextEditingController control,
    String etiqueta, {
    bool numero = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key('sunat-$clave'),
      controller: control,
      keyboardType: numero ? TextInputType.number : null,
      autocorrect: false,
      decoration: InputDecoration(labelText: etiqueta),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nueva = _actual == null;
    final archivo = _certificado;

    Widget seccion(String titulo) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Text(
        titulo,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        seccion('Firma digital'),
        OutlinedButton.icon(
          onPressed: _elegir,
          icon: const Icon(Icons.upload_file),
          label: Text(
            archivo?.nombre ??
                (nueva ? 'Elegir certificado .pem' : 'Cambiar certificado'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(
            'Un archivo .pem sin contraseña. Si tienes .pfx o .p12, pide que '
            'te lo conviertan.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        seccion('Usuario SOL'),
        _campo('usuario', _usuario, 'Usuario SOL'),
        CampoClave(
          key: const Key('sunat-clave'),
          control: _clave,
          etiqueta: nueva ? 'Clave SOL' : 'Clave SOL (vacía: no cambia)',
        ),
        const SizedBox(height: 8),
        seccion('Tu empresa'),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: CampoDocumento(
            campo: const Key('sunat-ruc'),
            control: _ruc,
            etiqueta: 'RUC',
            fijo: !nueva,
            onEncontrado: (datos) {
              _razon.text = datos.nombre;
              for (final (control, valor) in [
                (_comercial, datos.nombreComercial),
                (_direccion, datos.direccion),
                (_ubigeo, datos.ubigeo),
                (_departamento, datos.departamento),
                (_provincia, datos.provincia),
                (_distrito, datos.distrito),
              ]) {
                if (valor != null) control.text = valor;
              }
            },
          ),
        ),
        _campo('razon', _razon, 'Razón social'),
        _campo('comercial', _comercial, 'Nombre comercial (opcional)'),
        _campo('direccion', _direccion, 'Dirección fiscal'),
        _campo('ubigeo', _ubigeo, 'Ubigeo (6 dígitos)', numero: true),
        _campo('departamento', _departamento, 'Departamento'),
        _campo('provincia', _provincia, 'Provincia'),
        _campo('distrito', _distrito, 'Distrito'),
        seccion('Entorno'),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          selected: {_produccion},
          onSelectionChanged: (s) => setState(() => _produccion = s.first),
          segments: const [
            ButtonSegment(value: false, label: Text('Pruebas')),
            ButtonSegment(value: true, label: Text('Producción')),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(
            _produccion
                ? 'Los comprobantes tendrán validez real ante SUNAT.'
                : 'Para probar: los comprobantes no tienen validez.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: _produccion ? theme.colorScheme.error : null,
            ),
          ),
        ),
        BotonEnviar(texto: 'Guardar datos de SUNAT', enviar: _guardar),
      ],
    );
  }
}

/// Desde qué número sigue cada serie: para quien ya emitía con otro sistema.
class _Series extends StatelessWidget {
  final FacturacionRepository facturacion;
  final List<Serie> series;
  final Future<void> Function() onGuardado;

  const _Series({
    required this.facturacion,
    required this.series,
    required this.onGuardado,
  });

  Future<void> _editar(BuildContext context, Serie serie) async {
    final listo = await abrirFormulario<bool>(
      context,
      titulo: 'Serie ${serie.serie}',
      builder: (_) => _FormularioSerie(facturacion: facturacion, serie: serie),
    );
    if (listo == true) await onGuardado();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Numeración',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          'Si ya emitías con otro sistema, indica en qué número te quedaste.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        for (final serie in series)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: () => _editar(context, serie),
              padding: EdgeInsets.zero,
              child: ListTile(
                title: Text('${serie.serie} · ${serie.nombre}'),
                subtitle: Text('Último número: ${serie.ultimoNumero}'),
                trailing: const Icon(Icons.edit_outlined),
              ),
            ),
          ),
      ],
    );
  }
}

class _FormularioSerie extends StatefulWidget {
  final FacturacionRepository facturacion;
  final Serie serie;

  const _FormularioSerie({required this.facturacion, required this.serie});

  @override
  State<_FormularioSerie> createState() => _FormularioSerieState();
}

class _FormularioSerieState extends State<_FormularioSerie> {
  late final _numero = TextEditingController(
    text: '${widget.serie.ultimoNumero}',
  );

  @override
  void dispose() {
    _numero.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final numero = leerNumero(_numero.text);
    if (numero == null || numero < 0 || numero != numero.roundToDouble()) {
      throw const ApiException('Escribe un número entero.');
    }
    await widget.facturacion.guardarSerie(
      Serie(
        tipo: widget.serie.tipo,
        serie: widget.serie.serie,
        ultimoNumero: numero.toInt(),
      ),
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('serie-numero'),
        controller: _numero,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Último número emitido'),
      ),
      const SizedBox(height: 16),
      BotonEnviar(texto: 'Guardar', enviar: _guardar),
    ],
  );
}
