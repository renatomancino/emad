import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../data/aggiorna_notifiche.dart';
import '../comuni/barra_navigazione.dart';

/// Area del nutrizionista: Pazienti (dashboard), Calendario, Profilo e
/// abbonamento (NP_2_NUT, CLAUDE.md regola 8).
///
/// All'avvio e al ritorno in primo piano calcola gli avvisi "paziente senza
/// check-in da 3+ giorni" (RF_GN_3) e li mostra sul telefono una volta.
class NutrizionistaShell extends StatefulWidget {
  const NutrizionistaShell({super.key, required this.navigazione, this.dip});

  final StatefulNavigationShell navigazione;

  /// `null` nei test della sola navigazione.
  final Dipendenze? dip;

  @override
  State<NutrizionistaShell> createState() => _NutrizionistaShellState();
}

class _NutrizionistaShellState extends State<NutrizionistaShell>
    with WidgetsBindingObserver {
  AggiornaNotifiche? _notifiche;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final dip = widget.dip;
    if (dip != null) {
      _notifiche = AggiornaNotifiche(dip);
      _aggiorna();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState stato) {
    if (stato == AppLifecycleState.resumed) _aggiorna();
  }

  void _aggiorna() => unawaited(_notifiche?.nutrizionista());

  @override
  Widget build(BuildContext context) {
    final navigazione = widget.navigazione;
    return Scaffold(
      body: navigazione,
      bottomNavigationBar: BarraNavigazione(
        indice: navigazione.currentIndex,
        onSelezione: (indice) => navigazione.goBranch(
          indice,
          initialLocation: indice == navigazione.currentIndex,
        ),
        voci: const [
          VoceNavigazione(
            icona: Icons.groups_outlined,
            iconaSelezionata: Icons.groups,
            etichetta: Testi.pazienti,
          ),
          VoceNavigazione(
            icona: Icons.calendar_month_outlined,
            iconaSelezionata: Icons.calendar_month,
            etichetta: Testi.calendario,
          ),
          VoceNavigazione(
            icona: Icons.account_circle_outlined,
            iconaSelezionata: Icons.account_circle,
            etichetta: Testi.profiloAbbonamento,
          ),
        ],
      ),
    );
  }
}
