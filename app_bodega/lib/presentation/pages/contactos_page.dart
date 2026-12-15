import 'package:flutter/material.dart';

import '../../domain/entities/gestion.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/elegir_contacto.dart';

/// Los clientes o los proveedores: buscarlos, crearlos, cambiarlos y borrarlos.
class ContactosPage extends StatefulWidget {
  final AppModulo modulo;
  final ContactosRepository contactos;
  final TipoContacto tipo;
  final bool puedeEditar;

  /// Solo en clientes: abre su estado de cuenta. null: el rol no lo deja ver.
  final void Function(Contacto cliente)? onEstado;

  /// Solo en clientes: elegir a quién recibirle un anticipo o ponerle línea de
  /// crédito. null: el rol no puede.
  final VoidCallback? onAnticipo;
  final VoidCallback? onLinea;

  const ContactosPage({
    super.key,
    this.onEstado,
    this.onAnticipo,
    this.onLinea,
    required this.modulo,
    required this.contactos,
    required this.tipo,
    required this.puedeEditar,
  });

  @override
  State<ContactosPage> createState() => _ContactosPageState();
}

class _ContactosPageState extends State<ContactosPage> {
  final _lista = GlobalKey<DatosRemotosState<List<Contacto>>>();
  String _busqueda = '';

  Future<void> _editar([Contacto? contacto]) async {
    final cambio = await editarContacto(
      context,
      contactos: widget.contactos,
      tipo: widget.tipo,
      contacto: contacto,
    );
    if (cambio) await _lista.currentState?.recargar();
  }

  @override
  Widget build(BuildContext context) {
    final nombre = widget.tipo.nombre.toLowerCase();

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                onChanged: (v) => setState(() => _busqueda = v),
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre, documento o teléfono',
                  prefixIcon: Icon(Icons.search),
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            Expanded(
              child: DatosRemotos<List<Contacto>>(
                key: _lista,
                cargar: () => widget.contactos.listar(widget.tipo),
                builder: (context, todos, recargar) {
                  final visibles = [
                    for (final c in todos)
                      if (coincideContacto(c, _busqueda)) c,
                  ];

                  return RefreshIndicator(
                    onRefresh: recargar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                      children: [
                        if (visibles.isEmpty)
                          AppEmptyState(
                            icon: widget.modulo.icono,
                            title: todos.isEmpty
                                ? 'Todavía no hay ${widget.tipo.ruta}'
                                : 'Sin resultados',
                            message: todos.isEmpty && widget.puedeEditar
                                ? 'Crea el primero con "Nuevo $nombre".'
                                : 'Prueba con otro texto.',
                          ),
                        for (final c in visibles)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppCard(
                              onTap: widget.puedeEditar
                                  ? () => _editar(c)
                                  : widget.onEstado == null
                                  ? null
                                  : () => widget.onEstado!(c),
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                title: Text(c.nombre),
                                subtitle: Text(
                                  [
                                    ?c.documento,
                                    ?c.telefono,
                                    ?c.direccion,
                                  ].join(' · '),
                                ),
                                trailing: widget.onEstado == null
                                    ? widget.puedeEditar
                                          ? const Icon(Icons.edit_outlined)
                                          : null
                                    : IconButton(
                                        tooltip: 'Estado de cuenta',
                                        icon: const Icon(
                                          Icons.account_balance_wallet_outlined,
                                        ),
                                        onPressed: () => widget.onEstado!(c),
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            'Nuevo $nombre': _editar,
            'Recibir anticipo': ?widget.onAnticipo,
            'Línea de crédito': ?widget.onLinea,
          },
        ),
      ],
    );
  }
}
