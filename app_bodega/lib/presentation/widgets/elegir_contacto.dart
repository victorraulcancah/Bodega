import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/repositories/contactos_repository.dart';
import 'boton_enviar.dart';
import 'campo_documento.dart';
import 'datos_remotos.dart';
import 'dialogos.dart';
import 'hoja_formulario.dart';
import 'numeros.dart';

/// Hoja para elegir un cliente o proveedor; con [puedeCrear] permite anotar uno
/// nuevo ahí mismo. null si se cierra.
Future<Contacto?> elegirContacto(
  BuildContext context, {
  required ContactosRepository contactos,
  required TipoContacto tipo,
  bool puedeCrear = false,
}) => abrirFormulario<Contacto>(
  context,
  titulo: 'Elegir ${tipo.nombre.toLowerCase()}',
  builder: (_) =>
      _Elegir(contactos: contactos, tipo: tipo, puedeCrear: puedeCrear),
);

/// Crear o cambiar un contacto. Devuelve true si hubo cambios.
Future<bool> editarContacto(
  BuildContext context, {
  required ContactosRepository contactos,
  required TipoContacto tipo,
  Contacto? contacto,
}) async {
  final listo = await abrirFormulario<Object>(
    context,
    titulo: contacto == null
        ? 'Nuevo ${tipo.nombre.toLowerCase()}'
        : contacto.nombre,
    builder: (_) =>
        _Formulario(contactos: contactos, tipo: tipo, contacto: contacto),
  );
  return listo != null;
}

/// Si el nombre, documento o teléfono contienen lo buscado.
bool coincideContacto(Contacto c, String buscado) =>
    [c.nombre, c.documento, c.telefono]
        .whereType<String>()
        .join(' ')
        .toLowerCase()
        .contains(buscado.trim().toLowerCase());

class _Elegir extends StatefulWidget {
  final ContactosRepository contactos;
  final TipoContacto tipo;
  final bool puedeCrear;

  const _Elegir({
    required this.contactos,
    required this.tipo,
    required this.puedeCrear,
  });

  @override
  State<_Elegir> createState() => _ElegirState();
}

class _ElegirState extends State<_Elegir> {
  String _busqueda = '';

  Future<void> _nuevo() async {
    final nuevo = await abrirFormulario<Object>(
      context,
      titulo: 'Nuevo ${widget.tipo.nombre.toLowerCase()}',
      builder: (_) =>
          _Formulario(contactos: widget.contactos, tipo: widget.tipo),
    );
    if (nuevo is Contacto && mounted) Navigator.pop(context, nuevo);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('contacto-buscar'),
        onChanged: (v) => setState(() => _busqueda = v),
        decoration: const InputDecoration(
          hintText: 'Buscar por nombre o documento',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      if (widget.puedeCrear)
        TextButton.icon(
          onPressed: _nuevo,
          icon: const Icon(Icons.person_add),
          label: Text('Nuevo ${widget.tipo.nombre.toLowerCase()}'),
        ),
      SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.4,
        child: DatosRemotos<List<Contacto>>(
          cargar: () => widget.contactos.listar(widget.tipo),
          builder: (context, todos, _) {
            final visibles = [
              for (final c in todos)
                if (coincideContacto(c, _busqueda)) c,
            ];
            if (visibles.isEmpty) {
              return const Center(child: Text('No hay coincidencias.'));
            }
            return ListView(
              children: [
                for (final c in visibles)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.nombre),
                    subtitle: c.documento == null ? null : Text(c.documento!),
                    onTap: () => Navigator.pop(context, c),
                  ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class _Formulario extends StatefulWidget {
  final ContactosRepository contactos;
  final TipoContacto tipo;
  final Contacto? contacto;

  const _Formulario({
    required this.contactos,
    required this.tipo,
    this.contacto,
  });

  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  Contacto? get _actual => widget.contacto;

  late final _nombre = TextEditingController(text: _actual?.nombre);
  late final _documento = TextEditingController(text: _actual?.documento);
  late final _telefono = TextEditingController(text: _actual?.telefono);
  late final _direccion = TextEditingController(text: _actual?.direccion);

  @override
  void dispose() {
    _nombre.dispose();
    _documento.dispose();
    _telefono.dispose();
    _direccion.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_nombre.text.trim().isEmpty) {
      throw const ApiException('Escribe el nombre.');
    }
    String? texto(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();

    final guardado = await widget.contactos.guardar(
      widget.tipo,
      id: _actual?.id,
      nombre: _nombre.text.trim(),
      documento: texto(_documento),
      telefono: texto(_telefono),
      direccion: texto(_direccion),
    );
    if (mounted) Navigator.pop(context, guardado);
  }

  Future<void> _eliminar() async {
    final seguro = await confirmar(
      context,
      titulo: '¿Eliminar a ${_actual!.nombre}?',
      mensaje: 'Sus ventas, compras y cuentas se conservan.',
    );
    if (!seguro) return;

    try {
      await widget.contactos.eliminar(widget.tipo, _actual!.id);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  String? _error;

  Widget _campo(
    String clave,
    TextEditingController control,
    String etiqueta, {
    TextInputType? teclado,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key('contacto-$clave'),
      controller: control,
      keyboardType: teclado,
      inputFormatters: teclado == TextInputType.phone ? soloDigitos(12) : null,
      textCapitalization: teclado == null
          ? TextCapitalization.words
          : TextCapitalization.none,
      decoration: InputDecoration(labelText: etiqueta),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final proveedor = widget.tipo == TipoContacto.proveedor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Primero el documento: la lupa llena lo demás.
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: CampoDocumento(
            campo: const Key('contacto-documento'),
            control: _documento,
            etiqueta: proveedor ? 'RUC (opcional)' : 'DNI o RUC (opcional)',
            onEncontrado: (datos) {
              _nombre.text = datos.nombre;
              final direccion = datos.direccion;
              if (direccion != null) _direccion.text = direccion;
            },
          ),
        ),
        _campo(
          'nombre',
          _nombre,
          proveedor ? 'Nombre o razón social' : 'Nombre',
        ),
        _campo(
          'telefono',
          _telefono,
          'Teléfono (opcional)',
          teclado: TextInputType.phone,
        ),
        _campo('direccion', _direccion, 'Dirección (opcional)'),
        BotonEnviar(texto: 'Guardar', enviar: _guardar),
        if (_actual != null)
          TextButton.icon(
            onPressed: _eliminar,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar'),
          ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
