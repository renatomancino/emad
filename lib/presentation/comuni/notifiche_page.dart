import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/notifica.dart';
import '../../domain/repository/notifiche_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import 'animazioni.dart';
import 'formato_data.dart';
import 'stati_view.dart';

/// Testi dell'elenco notifiche (in un punto solo, così i test li trovano).
abstract final class TestiNotifiche {
  static const titolo = 'Notifiche';
  static const tutteLette = 'Segna tutte come lette';
  static const vuotoTitolo = 'Nessuna notifica';
  static const vuotoMessaggio =
      'Qui troverai i commenti del nutrizionista, i nuovi piani e gli avvisi '
      'sulle visite.';
  static const vuotoNutrizionista =
      'Qui troverai gli avvisi sui pazienti che non fanno check-in da qualche '
      'giorno e quelli sulle visite.';
}

/// Elenco delle notifiche in app (campanella, UC_GN_1): commento ricevuto,
/// nuovo piano, visite e, per il nutrizionista, pazienti senza check-in da
/// 3+ giorni (RF_GN_3). Le non lette sono evidenziate; il tocco la segna
/// letta e apre la schermata collegata.
class NotifichePage extends StatefulWidget {
  const NotifichePage({
    super.key,
    required this.repository,
    this.perNutrizionista = false,
    this.adesso = DateTime.now,
  });

  final NotificheRepository repository;
  final bool perNutrizionista;
  final DateTime Function() adesso;

  @override
  State<NotifichePage> createState() => _NotifichePageState();
}

class _NotifichePageState extends State<NotifichePage> {
  List<Notifica>? _elenco;
  Object? _errore;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    if (_errore != null) setState(() => _errore = null);
    try {
      if (widget.perNutrizionista) {
        // Calcolata all'apertura (nessun job sul server, docs/notifiche.md).
        await widget.repository.aggiornaAvvisiInattivita();
      }
      final elenco = await widget.repository.elenco();
      if (mounted) setState(() => _elenco = elenco);
    } catch (e) {
      if (!mounted) return;
      if (_elenco != null) {
        _avvisa(_messaggio(e));
      } else {
        setState(() => _errore = e);
      }
    }
  }

  String _messaggio(Object e) => e is ErroreOperazione
      ? e.messaggio
      : 'Non sono riuscito a caricare le notifiche.';

  void _avvisa(String testo) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(testo)));

  Future<void> _tuttelette() async {
    try {
      await widget.repository.segnaTutteLette();
      await _carica();
    } catch (e) {
      if (mounted) _avvisa(_messaggio(e));
    }
  }

  /// Schermata collegata alla notifica, se c'è.
  String? _destinazione(Notifica n) {
    if (widget.perNutrizionista) {
      // Avvisi sulle visite (prenotata o annullata dal paziente): si apre il
      // calendario (RF_GN_5, UC_GV_1); gli altri vanno alla scheda del
      // paziente.
      if (n.tipo.suVisita) return Rotte.nutCalendario;
      final id = n.riferimento['paziente_id'];
      return id is String ? Rotte.nutDettaglio(id) : null;
    }
    return switch (n.tipo) {
      TipoNotifica.commento => Rotte.pazienteCommenti,
      TipoNotifica.nuovoPiano => Rotte.pazienteDieta,
      _ when n.tipo.suVisita => Rotte.pazienteVisite,
      _ => null,
    };
  }

  Future<void> _apri(Notifica n) async {
    if (n.nonLetta) {
      try {
        await widget.repository.segnaLetta(n.id);
        final elenco = _elenco;
        if (mounted && elenco != null) {
          setState(() {
            _elenco = [
              for (final e in elenco)
                e.id == n.id ? e.copiaCon(lettaIl: widget.adesso()) : e,
            ];
          });
        }
      } catch (e) {
        if (mounted) _avvisa(_messaggio(e));
        return;
      }
    }
    final dove = _destinazione(n);
    if (dove == null || !mounted) return;
    GoRouter.maybeOf(context)?.go(dove);
  }

  @override
  Widget build(BuildContext context) {
    final elenco = _elenco;
    return Scaffold(
      appBar: AppBar(
        title: const Text(TestiNotifiche.titolo),
        actions: [
          if (elenco != null && elenco.any((n) => n.nonLetta))
            IconButton(
              key: const Key('tutte-lette'),
              tooltip: TestiNotifiche.tutteLette,
              icon: const Icon(Icons.done_all),
              onPressed: _tuttelette,
            ),
        ],
      ),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    final errore = _errore;
    if (errore != null) {
      return ErroreView(messaggio: _messaggio(errore), onRiprova: _carica);
    }
    final elenco = _elenco;
    if (elenco == null) return const CaricamentoView();
    return RefreshIndicator(
      onRefresh: _carica,
      child: elenco.isEmpty
          ? LayoutBuilder(
              builder: (context, v) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: v.maxHeight,
                  child: StatoVuotoView(
                    icona: Icons.notifications_none,
                    titolo: TestiNotifiche.vuotoTitolo,
                    messaggio: widget.perNutrizionista
                        ? TestiNotifiche.vuotoNutrizionista
                        : TestiNotifiche.vuotoMessaggio,
                  ),
                ),
              ),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: elenco.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _RigaNotifica(
                notifica: elenco[i],
                oggi: widget.adesso(),
                onTap: () => _apri(elenco[i]),
              ).entrata(context, i),
            ),
    );
  }
}

class _RigaNotifica extends StatelessWidget {
  const _RigaNotifica({
    required this.notifica,
    required this.oggi,
    required this.onTap,
  });

  final Notifica notifica;
  final DateTime oggi;
  final VoidCallback onTap;

  IconData get _icona => switch (notifica.tipo) {
    TipoNotifica.commento => Icons.chat_bubble_outline,
    TipoNotifica.nuovoPiano => Icons.restaurant_menu,
    TipoNotifica.inattivita => Icons.person_off_outlined,
    TipoNotifica.promemoriaPasto => Icons.alarm,
    TipoNotifica.visitaAnnullata => Icons.event_busy,
    _ => Icons.event,
  };

  /// "Oggi, 14:31", "Ieri, 09:05", "3 giorni fa", "ven 4 dic".
  String get _quando {
    final r = FormatoData.relativa(notifica.orario, oggi);
    final o = notifica.orario;
    final ora =
        '${o.hour.toString().padLeft(2, '0')}:'
        '${o.minute.toString().padLeft(2, '0')}';
    final maiuscola = '${r[0].toUpperCase()}${r.substring(1)}';
    return r == 'oggi' || r == 'ieri' ? '$maiuscola, $ora' : maiuscola;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colori;
    final nuova = notifica.nonLetta;
    // Card per notifica: le nuove hanno fondo tenue, icona piena e pallino.
    return Material(
      color: nuova ? c.primarioTonale : c.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.l),
        side: BorderSide(color: nuova ? c.primarioTonale : c.bordo),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: Key('notifica-${notifica.id}'),
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: nuova ? c.primario : c.superficieAlta,
            shape: BoxShape.circle,
          ),
          child: Icon(
            _icona,
            size: 22,
            color: nuova ? c.sulPrimario : c.testoSecondario,
          ),
        ),
        title: Text(
          notifica.titolo,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: t.bodyLarge?.copyWith(
            fontWeight: nuova ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        subtitle: Text(_quando),
        trailing: nuova
            ? Container(
                key: const Key('notifica-non-letta'),
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: c.accento,
                  shape: BoxShape.circle,
                ),
              )
            : null,
      ),
    );
  }
}
