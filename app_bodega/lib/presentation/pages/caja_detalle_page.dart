import 'package:flutter/material.dart';

import '../../domain/entities/caja.dart';
import '../../domain/repositories/caja_repository.dart';
import '../components/components.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/resumen_caja.dart';

/// Un turno de caja ya cerrado.
class CajaDetallePage extends StatelessWidget {
  final CajaRepository caja;
  final int id;

  const CajaDetallePage({super.key, required this.caja, required this.id});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.account_balance_wallet,
            title: 'Cierre de caja',
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: DatosRemotos<Caja>(
              cargar: () => caja.detalle(id),
              builder: (context, turno, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [ResumenCaja(caja: turno)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
