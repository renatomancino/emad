import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import '../../domain/regole/slot.dart';
import '../../domain/regole/visite.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/campanella.dart';
import '../comuni/componenti.dart';
import '../comuni/controlli.dart';
import '../comuni/formato_agenda.dart';
import '../comuni/segnaposto_page.dart';
import '../comuni/stati_view.dart';

/// Sezione Visite del paziente (UC_GV_2, UC_GV_4, RF_GV_5, RF_GV_8,
/// RF_GV_9, NP_1_PAZ): prossima visita con Annulla/Sposta se mancano almeno
/// [oreMinimeAnnullamento] ore, prenotazione di uno slot libero dentro la
/// finestra del nutrizionista (conferma immediata, una sola visita futura) e
/// storico delle visite. Giorni e orari sono di Roma.
class VisitePage extends StatefulWidget {
  const VisitePage({super.key, this.dip, this.adesso = DateTime.now});

  /// `null` nei test della sola navigazione: segnaposto senza dati.
  final Dipendenze? dip;
  final DateTime Function() adesso;

  @override
  State<VisitePage> createState() => _VisitePageState();
}

class _VisitePageState extends State<VisitePage> {
  List<Visita> _visite = const [];
  FinestraPrenotazione? _finestra;
  DisponibilitaSettimanale _disp = const DisponibilitaSettimanale();
  List<Intervallo> _occupati = const [];
  bool _caricamento = true;
  bool _inCorso = false;
  String? _errore;

  /// Avviso ancora da leggere (es. "Slot non più disponibile") mostrato in
  /// cima alla sezione di prenotazione, senza perdere il contesto.
  String? _avvisoPrenotazione;

  Dipendenze? get _dip => widget.dip;

  @override
  void initState() {
    super.initState();
    _dip?.agenda.addListener(_aggiornaInSilenzio);
    if (_dip != null) _carica();
  }

  @override
  void dispose() {
    _dip?.agenda.removeListener(_aggiornaInSilenzio);
    super.dispose();
  }

  void _aggiornaInSilenzio() => unawaited(_carica(silenzioso: true));

  Future<void> _carica({bool silenzioso = false}) async {
    final dip = _dip!;
    if (!silenzioso) {
      setState(() {
        _caricamento = true;
        _errore = null;
      });
    }
    try {
      // Le visite già finite diventano Svolte (SCD_2) prima di mostrarle.
      await dip.agenda.segnaVisiteSvolte();
      final r = await Future.wait<Object?>([
        dip.agenda.mieVisite(),
        dip.agenda.miaFinestra(),
        dip.agenda.disponibilitaDelMioNutrizionista(),
      ]);
      final visite = r[0]! as List<Visita>;
      final finestra = r[1] as FinestraPrenotazione?;
      final disp = r[2]! as DisponibilitaSettimanale;
      var occupati = const <Intervallo>[];
      if (statoFinestra(finestra, widget.adesso()) == StatoFinestra.aperta) {
        final (da, a) = _intervalloSlot(finestra!);
        occupati = await dip.agenda.intervalliOccupati(da: da, a: a);
      }
      if (!mounted) return;
      setState(() {
        _visite = visite;
        _finestra = finestra;
        _disp = disp;
        _occupati = occupati;
        _caricamento = false;
        _errore = null;
      });
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      if (silenzioso && _visite.isNotEmpty) return;
      setState(() {
        _errore = e.messaggio;
        _caricamento = false;
      });
    }
  }

  /// Giorni di cui servono gli slot: dalla finestra, ma non oltre
  /// [giorniMassimiSlot] da oggi.
  (DateTime, DateTime) _intervalloSlot(FinestraPrenotazione f) {
    final oggi = dataRoma(widget.adesso());
    final da = f.dal.isBefore(oggi) ? oggi : f.dal;
    final limite = DateTime(
      oggi.year,
      oggi.month,
      oggi.day + giorniMassimiSlot,
    );
    final a = f.al.isAfter(limite) ? limite : f.al;
    return (da, a.isBefore(da) ? da : a);
  }

  void _avviso(String testo, {VoidCallback? riprova}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(testo),
          action: riprova == null
              ? null
              : SnackBarAction(label: 'Riprova', onPressed: riprova),
        ),
      );
  }

  // ------------------------------------------------------------------- azioni

  Future<void> _prenota(Slot slot) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dialogo-prenota'),
        title: const Text('Prenotare la visita?'),
        content: Text(
          '${FormatoAgenda.lungaConOra(slot.inizio)} '
          '(${_disp.durataMin} minuti). Sarà confermata subito.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          FilledButton(
            key: const Key('conferma-prenota'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Prenota'),
          ),
        ],
      ),
    );
    if (conferma != true || !mounted) return;
    await _esegui(() => _dip!.agenda.prenota(slot.inizio), 'Visita prenotata.');
  }

  Future<void> _sposta(Visita v) async {
    final slot = await showModalBottomSheet<Slot>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ScegliSlotSheet(
        slot: _slotLiberi(escludi: v),
        durataMin: _disp.durataMin,
      ),
    );
    if (slot == null || !mounted) return;
    await _esegui(
      () => _dip!.agenda.spostaMia(v.id, slot.inizio),
      'Visita spostata.',
    );
  }

  Future<void> _annulla(Visita v) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dialogo-annulla'),
        title: const Text('Annullare la visita?'),
        content: Text(
          'La visita di ${FormatoAgenda.lungaConOra(v.inizio)} verrà '
          'annullata e l\'orario tornerà libero. Il tuo nutrizionista riceverà '
          'un avviso.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No, tienila'),
          ),
          FilledButton(
            key: const Key('conferma-annulla'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Annulla visita'),
          ),
        ],
      ),
    );
    if (conferma != true || !mounted) return;
    await _esegui(() => _dip!.agenda.annullaMia(v.id), 'Visita annullata.');
  }

  /// Esegue un'operazione dell'agenda; sugli errori mostra il messaggio e
  /// ricarica gli slot senza far perdere il contesto (CN003: "Slot non più
  /// disponibile"); sulla rete assente offre "Riprova".
  Future<void> _esegui(
    Future<Object?> Function() operazione,
    String esito,
  ) async {
    setState(() {
      _inCorso = true;
      _avvisoPrenotazione = null;
    });
    try {
      await operazione();
      if (!mounted) return;
      setState(() => _inCorso = false);
      _avviso(esito);
      await _carica(silenzioso: true);
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() {
        _inCorso = false;
        _avvisoPrenotazione = e.codice == 'CN003' ? e.messaggio : null;
      });
      _avviso(
        e.messaggio,
        riprova: e.codice == 'rete' ? () => _esegui(operazione, esito) : null,
      );
      // Lo slot può essere stato preso o la finestra cambiata: si aggiorna
      // quello che si vede.
      await _carica(silenzioso: true);
    }
  }

  // ---------------------------------------------------------------- dati derivati

  Visita? get _prossima => prossimaVisita(_visite, widget.adesso());

  StatoFinestra get _statoFinestra => statoFinestra(_finestra, widget.adesso());

  /// Slot liberi dentro la finestra; con [escludi] la visita da spostare non
  /// occupa lo slot.
  List<Slot> _slotLiberi({Visita? escludi}) {
    final f = _finestra;
    if (f == null || _statoFinestra != StatoFinestra.aperta) return const [];
    final (da, a) = _intervalloSlot(f);
    return generaSlot(
      disponibilita: _disp,
      occupati: [
        for (final o in _occupati)
          if (escludi == null || !o.sovrapposto(escludi.intervallo)) o,
      ],
      da: da,
      a: a,
      adesso: widget.adesso(),
    );
  }

  // ---------------------------------------------------------------- interfaccia

  @override
  Widget build(BuildContext context) {
    final dip = _dip;
    final azioni = [
      if (dip != null)
        Campanella(repository: dip.notifiche, rotta: Rotte.pazienteNotifiche),
      IconButton(
        tooltip: Testi.profilo,
        icon: const Icon(Icons.account_circle_outlined),
        onPressed: () => context.push(Rotte.pazienteProfilo),
      ),
    ];
    if (dip == null) {
      return SegnapostoPage(
        titolo: Testi.visite,
        sottotitolo: 'Prossima visita',
        icona: Icons.event,
        titoloVuoto: 'Nessuna visita in programma',
        descrizione:
            'Qui vedrai la prossima visita con il tuo nutrizionista e potrai '
            'prenotare un orario libero o annullare.',
        azioni: azioni,
      );
    }
    return Scaffold(
      appBar: IntestazioneSezione(
        titolo: Testi.visite,
        sottotitolo: 'Prossima visita',
        azioni: azioni,
      ),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    if (_caricamento) return const CaricamentoView();
    if (_errore != null) {
      return ErroreView(messaggio: _errore!, onRiprova: _carica);
    }
    final prossima = _prossima;
    final passate = [
      for (final v in _visite)
        if (v != prossima) v,
    ]..sort((a, b) => b.inizio.compareTo(a.inizio));
    return RefreshIndicator(
      onRefresh: _carica,
      child: ListView(
        key: const Key('elenco-visite'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (prossima != null) _schedaProssima(prossima),
          if (prossima == null) _sezionePrenota(),
          const SizedBox(height: 24),
          Text(
            'Visite passate',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (passate.isEmpty)
            Text(
              'Nessuna visita passata.',
              key: const Key('nessuna-visita-passata'),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: context.colori.testoSecondario),
            )
          else
            for (final v in passate) _RigaStorico(visita: v),
        ],
      ),
    );
  }

  Widget _schedaProssima(Visita v) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final modificabile = pazientePuoModificare(v, widget.adesso());
    final finestraAperta = _statoFinestra == StatoFinestra.aperta;
    return SchedaSezione(
      key: const Key('prossima-visita-card'),
      titolo: 'Prossima visita',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            FormatoAgenda.giornoLungo(v.inizio),
            key: const Key('prossima-giorno'),
            style: testo.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            '${FormatoAgenda.fasciaOraria(v.intervallo)} · con il tuo '
            'nutrizionista',
            key: const Key('prossima-ora'),
            style: testo.bodyLarge,
          ),
          const SizedBox(height: 8),
          EtichettaStato(
            testo: v.stato == StatoVisita.prenotata
                ? 'Prenotata da te'
                : 'Fissata dal nutrizionista',
          ),
          const SizedBox(height: 12),
          if (modificabile) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (finestraAperta)
                  OutlinedButton.icon(
                    key: const Key('sposta-visita'),
                    onPressed: _inCorso ? null : () => _sposta(v),
                    icon: const Icon(Icons.event_repeat),
                    label: const Text('Sposta'),
                  ),
                OutlinedButton.icon(
                  key: const Key('annulla-visita'),
                  onPressed: _inCorso ? null : () => _annulla(v),
                  icon: const Icon(Icons.event_busy),
                  label: const Text('Annulla'),
                ),
              ],
            ),
            if (!finestraAperta)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Per spostarla contatta il tuo nutrizionista.',
                  style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                ),
              ),
          ] else
            Text(
              'Mancano meno di $oreMinimeAnnullamento ore: non puoi più '
              'annullarla o spostarla da qui. Contatta il tuo nutrizionista.',
              key: const Key('oltre-termine'),
              style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
            ),
        ],
      ),
    );
  }

  Widget _sezionePrenota() {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final stato = _statoFinestra;
    Widget messaggio(String t, {Key? key}) => SchedaSezione(
      titolo: 'Prenota una visita',
      child: Text(
        t,
        key: key ?? const Key('messaggio-prenotazione'),
        style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
      ),
    );
    switch (stato) {
      case StatoFinestra.nonImpostata:
        return messaggio(
          'Contatta il tuo nutrizionista per fissare la prossima visita.',
        );
      case StatoFinestra.nonAncoraAperta:
        return messaggio(
          'La prenotazione si aprirà il ${FormatoAgenda.dataLunga(_finestra!.dal)}.',
        );
      case StatoFinestra.chiusa:
        return messaggio(
          'La finestra di prenotazione è chiusa. Contatta il tuo '
          'nutrizionista per fissare la prossima visita.',
        );
      case StatoFinestra.aperta:
        break;
    }
    final slot = _slotLiberi();
    final perGiorno = raggruppaPerGiorno(slot);
    return SchedaSezione(
      key: const Key('prenota'),
      titolo: 'Prenota una visita',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Puoi prenotare fino al ${FormatoAgenda.dataLunga(_finestra!.al)}. '
            'La visita dura ${_disp.durataMin} minuti.',
            style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
          ),
          if (_avvisoPrenotazione != null) ...[
            const SizedBox(height: 12),
            MessaggioErrore(messaggio: _avvisoPrenotazione!),
          ],
          const SizedBox(height: 12),
          if (perGiorno.isEmpty)
            Text(
              'Nessun orario libero in questo periodo. Contatta il tuo '
              'nutrizionista.',
              key: const Key('nessuno-slot'),
              style: testo.bodyMedium,
            )
          else
            for (final e in perGiorno.entries) ...[
              Text(FormatoAgenda.dataLunga(e.key), style: testo.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in e.value)
                    ActionChip(
                      key: Key('slot-${s.inizio.millisecondsSinceEpoch}'),
                      label: Text(FormatoAgenda.ora(s.inizio)),
                      onPressed: _inCorso ? null : () => _prenota(s),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

/// Una visita passata, annullata o svolta, con il suo stato a parole.
class _RigaStorico extends StatelessWidget {
  const _RigaStorico({required this.visita});

  final Visita visita;

  @override
  Widget build(BuildContext context) {
    final annullata = visita.stato == StatoVisita.annullata;
    return RigaElenco(
      key: Key('storico-${visita.id}'),
      leading: IconaTonale(
        icona: annullata ? Icons.event_busy : Icons.event_available,
        dimensione: 40,
      ),
      titolo: FormatoAgenda.conOra(visita.inizio),
      sottotitolo: switch (visita.stato) {
        StatoVisita.svolta => 'Svolta',
        StatoVisita.annullata => 'Annullata',
        StatoVisita.prenotata => 'Prenotata',
        StatoVisita.fissata => 'Fissata',
      },
    );
  }
}

/// Scelta del nuovo slot per spostare la visita (RF_GV_9), nella stessa
/// finestra e con gli stessi orari liberi della prenotazione.
class _ScegliSlotSheet extends StatelessWidget {
  const _ScegliSlotSheet({required this.slot, required this.durataMin});

  final List<Slot> slot;
  final int durataMin;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final perGiorno = raggruppaPerGiorno(slot);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        key: const Key('sposta-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Scegli il nuovo orario', style: testo.titleLarge),
          const SizedBox(height: 4),
          Text(
            'La visita dura $durataMin minuti.',
            style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
          ),
          const SizedBox(height: 12),
          if (perGiorno.isEmpty)
            Text(
              'Nessun altro orario libero: contatta il tuo nutrizionista.',
              style: testo.bodyMedium,
            )
          else
            for (final e in perGiorno.entries) ...[
              Text(FormatoAgenda.dataLunga(e.key), style: testo.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in e.value)
                    ActionChip(
                      key: Key('nuovo-slot-${s.inizio.millisecondsSinceEpoch}'),
                      label: Text(FormatoAgenda.ora(s.inizio)),
                      onPressed: () => Navigator.pop(context, s),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}
