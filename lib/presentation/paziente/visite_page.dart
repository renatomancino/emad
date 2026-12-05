import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../comuni/campanella.dart';
import '../comuni/segnaposto_page.dart';

/// Sezione Visite del paziente (segnaposto fino alla fase 4, NP_1_PAZ:
/// UC_GV_2, UC_GV_4). Stessa intestazione delle altre sezioni, con
/// campanella e profilo.
class VisitePage extends StatelessWidget {
  const VisitePage({super.key, this.dip});

  /// `null` nei test della sola navigazione: niente campanella.
  final Dipendenze? dip;

  @override
  Widget build(BuildContext context) {
    final dip = this.dip;
    return SegnapostoPage(
      titolo: Testi.visite,
      sottotitolo: 'Prossima visita',
      icona: Icons.event,
      titoloVuoto: 'Nessuna visita in programma',
      descrizione:
          'Qui vedrai la prossima visita con il tuo nutrizionista e potrai '
          'prenotare un orario libero o annullare.',
      azioni: [
        if (dip != null)
          Campanella(repository: dip.notifiche, rotta: Rotte.pazienteNotifiche),
        IconButton(
          tooltip: Testi.profilo,
          icon: const Icon(Icons.account_circle_outlined),
          onPressed: () => context.push(Rotte.pazienteProfilo),
        ),
      ],
    );
  }
}
