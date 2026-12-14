import 'package:material_ui/material_ui.dart';

import '../comuni/componenti.dart';
import 'formato_agenda.dart';

/// Prossima e ultima visita di un paziente (RF_GV_3), in ora di Roma. Usata
/// nella scheda del paziente e riusabile dove serve lo stesso riepilogo.
class SchedaProssimaUltimaVisita extends StatelessWidget {
  const SchedaProssimaUltimaVisita({
    super.key,
    required this.prossima,
    required this.ultima,
  });

  final DateTime? prossima;
  final DateTime? ultima;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RigaElenco(
          key: const Key('prossima-visita'),
          leading: const IconaTonale(icona: Icons.event, dimensione: 40),
          titolo: 'Prossima visita',
          sottotitolo: prossima == null
              ? 'Nessuna visita fissata'
              : FormatoAgenda.conOra(prossima!),
        ),
        const SizedBox(height: 8),
        RigaElenco(
          key: const Key('ultima-visita'),
          leading: const IconaTonale(icona: Icons.history, dimensione: 40),
          titolo: 'Ultima visita',
          sottotitolo: ultima == null
              ? 'Nessuna visita svolta'
              : FormatoAgenda.conOra(ultima!),
        ),
      ],
    );
  }
}

/// Riga compatta "Visita: gio 14 gen, 14:30" per l'elenco pazienti.
String testoVisitaCompatto(DateTime? prossima) => prossima == null
    ? 'Nessuna visita'
    : 'Visita: ${FormatoAgenda.conOra(prossima)}';
