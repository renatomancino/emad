import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../data/aggiorna_notifiche.dart';
import '../../domain/repository/promemoria_locali.dart';
import '../comuni/barra_navigazione.dart';

/// Area del paziente: barra inferiore con le quattro sezioni Oggi, Dieta,
/// Andamento e Visite, raggiungibili con un tocco (RNF_U_6, NP_1_PAZ).
///
/// Sulla voce Andamento un badge conta i commenti del nutrizionista non
/// ancora letti (UC_GC_2, RF_GC_2). Il conteggio si aggiorna all'avvio, al
/// cambio di sezione, quando l'app torna in primo piano e dopo "segna come
/// letti" (nessun aggiornamento in tempo reale: vedi docs/notifiche.md).
///
/// Qui si tengono allineati anche i promemoria del telefono (UC_GN_1,
/// SC_GN_1): all'avvio, al ritorno in primo piano, quando cambia il piano,
/// dopo un check-in e quando cambiano le preferenze ([AggiornaNotifiche]).
class PazienteShell extends StatefulWidget {
  const PazienteShell({super.key, required this.navigazione, this.dip});

  final StatefulNavigationShell navigazione;

  /// `null` nei test della sola navigazione: niente badge.
  final Dipendenze? dip;

  @override
  State<PazienteShell> createState() => _PazienteShellState();
}

class _PazienteShellState extends State<PazienteShell>
    with WidgetsBindingObserver {
  int _nonLetti = 0;
  int _richiesta = 0;
  AggiornaNotifiche? _notifiche;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final dip = widget.dip;
    dip?.commenti.addListener(_aggiorna);
    dip?.checkIn.addListener(_aggiorna);
    if (dip != null) {
      _notifiche = AggiornaNotifiche(dip);
      dip.piani.addListener(_aggiornaPromemoria);
      dip.checkIn.addListener(_aggiornaPromemoria);
      dip.notifiche.addListener(_aggiornaPromemoria);
      // Prenotare, annullare o spostare una visita riprogramma il promemoria
      // (RF_GN_4).
      dip.agenda.addListener(_aggiornaPromemoria);
      unawaited(_avvio(dip));
    }
    _aggiorna();
  }

  /// Primo avvio dell'area paziente: chiede il permesso di notifica (Android
  /// 13+) se i promemoria sono attivi, poi programma. Se l'utente rifiuta,
  /// l'app resta usabile e il Profilo spiega come attivarle.
  Future<void> _avvio(Dipendenze dip) async {
    try {
      await dip.promemoria.inizializza();
      if (await dip.promemoria.permesso() == PermessoNotifiche.negato) {
        final p = await dip.notifiche.preferenze();
        if (p.promemoriaPasti || p.promemoriaVisite) {
          await dip.promemoria.chiediPermesso();
        }
      }
    } catch (_) {
      // Senza rete si riprova al prossimo aggiornamento.
    }
    _aggiornaPromemoria();
  }

  void _aggiornaPromemoria() => unawaited(_notifiche?.paziente());

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final dip = widget.dip;
    dip?.commenti.removeListener(_aggiorna);
    dip?.checkIn.removeListener(_aggiorna);
    dip?.piani.removeListener(_aggiornaPromemoria);
    dip?.checkIn.removeListener(_aggiornaPromemoria);
    dip?.notifiche.removeListener(_aggiornaPromemoria);
    dip?.agenda.removeListener(_aggiornaPromemoria);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState stato) {
    if (stato == AppLifecycleState.resumed) {
      _aggiorna();
      _aggiornaPromemoria();
    }
  }

  void _aggiorna() => unawaited(_conta());

  Future<void> _conta() async {
    final dip = widget.dip;
    if (dip == null) return;
    final numero = ++_richiesta;
    try {
      final id = await dip.collegamento.mioPazienteId();
      final n = id == null ? 0 : await dip.commenti.nonLetti(id);
      if (!mounted || numero != _richiesta || n == _nonLetti) return;
      setState(() => _nonLetti = n);
    } catch (_) {
      // Senza rete il badge resta com'era: non blocca la navigazione.
    }
  }

  @override
  Widget build(BuildContext context) {
    final navigazione = widget.navigazione;
    return Scaffold(
      body: navigazione,
      bottomNavigationBar: BarraNavigazione(
        indice: navigazione.currentIndex,
        onSelezione: (indice) {
          _aggiorna();
          navigazione.goBranch(
            indice,
            // Un secondo tocco sulla sezione aperta torna al suo inizio.
            initialLocation: indice == navigazione.currentIndex,
          );
        },
        voci: [
          const VoceNavigazione(
            icona: Icons.today_outlined,
            iconaSelezionata: Icons.today,
            etichetta: Testi.oggi,
          ),
          const VoceNavigazione(
            icona: Icons.restaurant_menu_outlined,
            iconaSelezionata: Icons.restaurant_menu,
            etichetta: Testi.dieta,
          ),
          VoceNavigazione(
            icona: Icons.show_chart_outlined,
            iconaSelezionata: Icons.show_chart,
            etichetta: Testi.andamento,
            badge: _nonLetti,
            chiaveBadge: const Key('badge-commenti'),
            tooltip: _nonLetti > 0
                ? '${Testi.andamento}, $_nonLetti commenti nuovi'
                : null,
          ),
          const VoceNavigazione(
            icona: Icons.event_outlined,
            iconaSelezionata: Icons.event,
            etichetta: Testi.visite,
          ),
        ],
      ),
    );
  }
}
