import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/repository/notifiche_repository.dart';

/// Icona campanella con il numero di notifiche non lette (UC_GN_1): apre
/// l'elenco in app. Si aggiorna quando il repository avvisa (lette,
/// preferenze) e alla costruzione della sezione.
class Campanella extends StatefulWidget {
  const Campanella({super.key, required this.repository, required this.rotta});

  final NotificheRepository repository;

  /// Rotta dell'elenco (paziente o nutrizionista).
  final String rotta;

  @override
  State<Campanella> createState() => _CampanellaState();
}

class _CampanellaState extends State<Campanella> {
  int _n = 0;
  int _richiesta = 0;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_aggiorna);
    _aggiorna();
  }

  @override
  void dispose() {
    widget.repository.removeListener(_aggiorna);
    super.dispose();
  }

  void _aggiorna() => unawaited(_conta());

  Future<void> _conta() async {
    final numero = ++_richiesta;
    try {
      final n = await widget.repository.nonLette();
      if (mounted && numero == _richiesta && n != _n) setState(() => _n = n);
    } catch (_) {
      // Senza rete la campanella resta com'era.
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('campanella'),
      tooltip: _n > 0 ? 'Notifiche, $_n non lette' : 'Notifiche',
      onPressed: () async {
        await context.push(widget.rotta);
        _aggiorna();
      },
      icon: Badge(
        key: _n > 0 ? const Key('badge-notifiche') : null,
        isLabelVisible: _n > 0,
        label: Text(_n > 99 ? '99+' : '$_n'),
        child: Icon(
          _n > 0
              ? Icons.notifications_active_outlined
              : Icons.notifications_none,
        ),
      ),
    );
  }
}
