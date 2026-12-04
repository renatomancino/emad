import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';

/// Area del paziente: barra inferiore con le quattro sezioni Oggi, Dieta,
/// Andamento e Visite, raggiungibili con un tocco (RNF_U_6, NP_1_PAZ).
///
/// Sulla voce Andamento un badge conta i commenti del nutrizionista non
/// ancora letti (UC_GC_2, RF_GC_2). Il conteggio si aggiorna all'avvio, al
/// cambio di sezione, quando l'app torna in primo piano e dopo "segna come
/// letti" (nessun aggiornamento in tempo reale: vedi docs/notifiche.md).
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.dip?.commenti.addListener(_aggiorna);
    widget.dip?.checkIn.addListener(_aggiorna);
    _aggiorna();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.dip?.commenti.removeListener(_aggiorna);
    widget.dip?.checkIn.removeListener(_aggiorna);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState stato) {
    if (stato == AppLifecycleState.resumed) _aggiorna();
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigazione.currentIndex,
        onDestinationSelected: (indice) {
          _aggiorna();
          navigazione.goBranch(
            indice,
            // Un secondo tocco sulla sezione aperta torna al suo inizio.
            initialLocation: indice == navigazione.currentIndex,
          );
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: Testi.oggi,
          ),
          const NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu),
            label: Testi.dieta,
          ),
          NavigationDestination(
            icon: _ConBadge(
              n: _nonLetti,
              child: const Icon(Icons.show_chart_outlined),
            ),
            selectedIcon: _ConBadge(
              n: _nonLetti,
              child: const Icon(Icons.show_chart),
            ),
            label: Testi.andamento,
            tooltip: _nonLetti > 0
                ? '${Testi.andamento}, $_nonLetti commenti nuovi'
                : null,
          ),
          const NavigationDestination(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event),
            label: Testi.visite,
          ),
        ],
      ),
    );
  }
}

class _ConBadge extends StatelessWidget {
  const _ConBadge({required this.n, required this.child});

  final int n;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge(
    key: n > 0 ? const Key('badge-commenti') : null,
    isLabelVisible: n > 0,
    label: Text(n > 99 ? '99+' : '$n'),
    child: child,
  );
}
