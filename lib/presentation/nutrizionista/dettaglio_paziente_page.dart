import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/dashboard.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/piano.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/repository/pazienti_repository.dart';
import '../comuni/archiviazione_dialog.dart';
import '../comuni/componenti.dart';
import '../comuni/errore_limite_dialog.dart';
import '../comuni/formato_agenda.dart';
import '../comuni/formato_data.dart';
import '../comuni/registra_peso_sheet.dart';
import '../comuni/segnaposto_page.dart' show EtichettaStato;
import '../comuni/scheda_visite.dart';
import '../comuni/semaforo_view.dart';
import '../comuni/stati_view.dart';
import '../nutrizionista/alimenti/ricerca_alimento.dart' show formattaValore;
import '../paziente/andamento_page.dart';
import 'aderenza_per_pasto_view.dart';
import 'commento_sheet.dart';
import 'finestra_prenotazione_card.dart';
import '../paziente/storico_page.dart';
import '../comuni/design.dart';

/// Sezioni del dettaglio paziente (UC_GAD_2, RF_GAD_3); "Per pasto" è
/// l'aderenza per pasto (UC_GM_3, RF_GM_5).
enum SezioneDettaglio {
  checkIn('Check-in'),
  andamento('Andamento'),
  perPasto('Per pasto'),
  commenti('Commenti'),
  piano('Piano'),
  visite('Visite');

  const SezioneDettaglio(this.etichetta);

  final String etichetta;
}

/// Dettaglio di un paziente visto dal nutrizionista (UC_GAD_2, SC_GAD_1,
/// SD_3, RF_GAD_3, RF_GV_3, NP_2_NUT): tutto ciò che serve prima della
/// visita.
///
/// Intestazione con stato, semaforo (spiegazione al tocco), ultimo check-in
/// e visite, caricata con `dashboard_pazienti` per un solo paziente (stessi
/// dati e stesso calcolo della dashboard). Ogni sezione è una scheda e
/// carica i propri dati solo quando si apre. Il paziente non si elimina:
/// c'è solo Archivia / Riattiva. Le policy RLS mostrano solo i pazienti del
/// nutrizionista collegato: un id di un altro paziente dà "non trovato".
class DettaglioPazientePage extends StatefulWidget {
  const DettaglioPazientePage({
    super.key,
    required this.dip,
    required this.pazienteId,
    this.nomePaziente,
    this.adesso = DateTime.now,
  });

  final Dipendenze dip;
  final String pazienteId;
  final String? nomePaziente;
  final DateTime Function() adesso;

  @override
  State<DettaglioPazientePage> createState() => _DettaglioPazientePageState();
}

class _DettaglioPazientePageState extends State<DettaglioPazientePage>
    with SingleTickerProviderStateMixin {
  late final TabController _schede = TabController(
    length: SezioneDettaglio.values.length,
    vsync: this,
  );
  RigaDashboard? _riga;
  StatoAbbonamento? _abbonamento;
  Object? _errore;
  bool _trovato = true;

  @override
  void initState() {
    super.initState();
    widget.dip.pazienti.addListener(_aggiornaInSilenzio);
    widget.dip.checkIn.addListener(_aggiornaInSilenzio);
    _carica();
  }

  @override
  void dispose() {
    widget.dip.pazienti.removeListener(_aggiornaInSilenzio);
    widget.dip.checkIn.removeListener(_aggiornaInSilenzio);
    _schede.dispose();
    super.dispose();
  }

  void _aggiornaInSilenzio() => unawaited(_carica());

  Future<void> _carica() async {
    setState(() => _errore = null);
    try {
      final r = await Future.wait([
        widget.dip.pazienti.dashboard(pazienteId: widget.pazienteId),
        widget.dip.abbonamento.stato(),
      ]);
      if (!mounted) return;
      final righe = r[0] as List<RigaDashboard>;
      setState(() {
        _riga = righe.isEmpty ? null : righe.first;
        _trovato = righe.isNotEmpty;
        _abbonamento = r[1] as StatoAbbonamento;
      });
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() => _errore = e);
    }
  }

  String get _nome => _riga?.nome ?? widget.nomePaziente ?? 'Paziente';

  bool get _archiviato => _riga?.stato == StatoPaziente.archiviato;

  void _avviso(String testo) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(testo)));

  void _apri(String rotta) => context.push(rotta, extra: _nome);

  Future<void> _registraPeso() async {
    final salvata = await registraPeso(
      context,
      repository: widget.dip.misure,
      pazienteId: widget.pazienteId,
      adesso: widget.adesso(),
    );
    if (salvata == null || !mounted) return;
    _avviso('Peso salvato: ${formattaValore(salvata.valoreKg)} kg.');
  }

  /// Apre il calendario sul paziente per fissare (o spostare) la visita
  /// (UC_GV_1).
  void _fissaVisita() =>
      context.go(Rotte.nutCalendarioPaziente(widget.pazienteId));

  void _commenta() {
    _schede.animateTo(SezioneDettaglio.checkIn.index);
    _avviso('Tocca un check-in per commentarlo.');
  }

  /// Generazione dello storico: dopo un commento si ricarica (UC_GC_1).
  int _versioneStorico = 0;

  /// Tocco su un check-in: dettagli e commento (UC_GC_1, SC_GC_1).
  Future<void> _apriCheckIn(VoceStorico voce) async {
    if (voce.checkIn.id == null) return;
    final salvato = await apriCommentoCheckIn(
      context,
      voce: voce,
      repository: widget.dip.commenti,
      solaLettura: _archiviato,
      adesso: widget.adesso,
    );
    if (salvato && mounted) setState(() => _versioneStorico++);
  }

  Future<void> _esegui(Future<void> Function() azione, String conferma) async {
    final router = GoRouter.of(context);
    try {
      await azione();
      if (!mounted) return;
      _avviso(conferma);
      // Si torna all'elenco, che mostra il nuovo stato.
      if (router.canPop()) router.pop();
    } on ErroreLimitePiano catch (e) {
      if (!mounted) return;
      await mostraErroreLimite(
        context,
        e,
        onCambiaPiano: () => context.go(Rotte.nutProfilo),
        onArchivia: () {
          if (router.canPop()) router.pop();
        },
      );
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      _avviso(e.messaggio);
    }
  }

  Future<void> _archivia() async {
    final ok = await confermaArchiviazione(
      context,
      nome: _nome,
      pianoFree: _abbonamento?.piano == PianoAbbonamento.free,
    );
    if (!ok) return;
    await _esegui(
      () => widget.dip.pazienti.archivia(widget.pazienteId),
      '$_nome archiviato.',
    );
  }

  Future<void> _riattiva() => _esegui(
    () => widget.dip.pazienti.riattiva(widget.pazienteId),
    '$_nome di nuovo attivo.',
  );

  @override
  Widget build(BuildContext context) {
    final riga = _riga;
    if (riga == null) {
      final errore = _errore;
      return Scaffold(
        appBar: AppBar(title: Text(_nome)),
        body: errore != null
            ? ErroreView(
                messaggio: errore is ErroreOperazione
                    ? errore.messaggio
                    : Testi.erroreRete,
                onRiprova: _carica,
              )
            : _trovato
            ? const CaricamentoView()
            : const StatoVuotoView(
                icona: Icons.person_off_outlined,
                titolo: 'Paziente non trovato',
                messaggio: 'Il paziente non è tra quelli che segui.',
              ),
      );
    }
    final archiviato = _archiviato;
    return Scaffold(
      appBar: AppBar(
        title: Text(_nome),
        actions: [
          // Menu azioni: Archivia / Riattiva. Nessuna eliminazione (RF_GI_4).
          PopupMenuButton<String>(
            key: const Key('menu-azioni'),
            tooltip: 'Altre azioni',
            onSelected: (v) => v == 'archivia' ? _archivia() : _riattiva(),
            itemBuilder: (context) => [
              if (!archiviato)
                const PopupMenuItem(value: 'archivia', child: Text('Archivia')),
              if (archiviato && !riga.archiviatoDalPaziente)
                const PopupMenuItem(value: 'riattiva', child: Text('Riattiva')),
            ],
          ),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: _Intestazione(
              riga: riga,
              oggi: widget.adesso(),
              azioni: archiviato
                  ? _AzioniArchiviato(
                      riattivabile: !riga.archiviatoDalPaziente,
                      onRiattiva: _riattiva,
                    )
                  : _AzioniRapide(
                      onObiettivi: () =>
                          _apri(Rotte.nutObiettivi(widget.pazienteId)),
                      onPiano: () => _apri(Rotte.nutPiano(widget.pazienteId)),
                      onPeso: _registraPeso,
                      onVisita: _fissaVisita,
                      onCommenta: _commenta,
                    ),
            ),
          ),
          // Schede sotto l'intestazione, fisse in alto quando si scorre.
          SliverPersistentHeader(
            pinned: true,
            delegate: _SchedeFisse(
              colore: context.colori.sfondo,
              barra: TabBar(
                controller: _schede,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  for (final s in SezioneDettaglio.values)
                    Tab(key: Key('scheda-${s.name}'), text: s.etichetta),
                ],
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _schede,
          children: [
            for (final s in SezioneDettaglio.values) _sezione(s, riga),
          ],
        ),
      ),
    );
  }

  Widget _sezione(SezioneDettaglio s, RigaDashboard riga) => switch (s) {
    SezioneDettaglio.checkIn => StoricoPage(
      key: ValueKey('storico-$_versioneStorico'),
      dip: widget.dip,
      pazienteId: widget.pazienteId,
      adesso: widget.adesso,
      incorporata: true,
      onVoce: _apriCheckIn,
      solaLettura: _archiviato,
    ),
    SezioneDettaglio.andamento => AndamentoPage(
      dip: widget.dip,
      pazienteId: widget.pazienteId,
      nomePaziente: _nome,
      adesso: widget.adesso,
      incorporata: true,
      solaLettura: _archiviato,
    ),
    SezioneDettaglio.perPasto => AderenzaPerPastoView(
      dip: widget.dip,
      pazienteId: widget.pazienteId,
      adesso: widget.adesso,
      onApriPiano: _archiviato
          ? null
          : () => _apri(Rotte.nutPiano(widget.pazienteId)),
    ),
    SezioneDettaglio.commenti => _SezioneCommenti(
      dip: widget.dip,
      pazienteId: widget.pazienteId,
    ),
    SezioneDettaglio.piano => _SezionePiano(
      dip: widget.dip,
      pazienteId: widget.pazienteId,
      solaLettura: _archiviato,
      onModifica: () => _apri(Rotte.nutPiano(widget.pazienteId)),
      onObiettivi: () => _apri(Rotte.nutObiettivi(widget.pazienteId)),
    ),
    SezioneDettaglio.visite => _SezioneVisite(
      dip: widget.dip,
      adesso: widget.adesso,
      riga: riga,
      solaLettura: _archiviato,
      onFissa: _fissaVisita,
    ),
  };
}

class _Intestazione extends StatelessWidget {
  const _Intestazione({
    required this.riga,
    required this.oggi,
    required this.azioni,
  });

  final RigaDashboard riga;
  final DateTime oggi;
  final Widget azioni;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final archiviato = riga.stato == StatoPaziente.archiviato;
    final ultimo = riga.ultimoCheckIn;
    final prossima = riga.prossimaVisita;
    final ultima = riga.ultimaVisita;
    TextStyle? secondario = testo.bodyMedium?.copyWith(
      color: c.testoSecondario,
    );
    Widget info(IconData icona, String testoRiga) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(icona, size: 18, color: c.testoSecondario),
          const SizedBox(width: 8),
          Expanded(child: Text(testoRiga, style: secondario)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Spazi.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AvatarIniziali(
                    nome: riga.nome,
                    dimensione: 56,
                    anello: archiviato
                        ? c.bordo
                        : riga.semaforoAl(oggi).colore(context),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        EtichettaStato(
                          testo: riga.stato.etichetta,
                          tono: archiviato
                              ? TonoStato.neutro
                              : TonoStato.positivo,
                        ),
                        // Archiviati fuori dal semaforo, come nella dashboard.
                        if (!archiviato)
                          PillolaSemaforo(
                            semaforo: riga.semaforoAl(oggi),
                            media: riga.media3Giorni,
                            onTap: () => mostraSpiegazioneSemaforo(context),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              info(
                Icons.check_circle_outline,
                ultimo == null
                    ? 'Nessun check-in'
                    : 'Ultimo check-in: ${FormatoData.relativa(ultimo, oggi)}',
              ),
              info(
                Icons.event_outlined,
                prossima == null
                    ? 'Nessuna visita fissata'
                    : 'Prossima visita: ${FormatoAgenda.conOra(prossima)}',
              ),
              if (ultima != null)
                info(
                  Icons.history,
                  'Ultima visita: ${FormatoAgenda.conOra(ultima)}',
                ),
              const SizedBox(height: Spazi.l),
              azioni,
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra delle schede fissata in alto sotto l'intestazione del paziente.
class _SchedeFisse extends SliverPersistentHeaderDelegate {
  _SchedeFisse({required this.barra, required this.colore});

  final TabBar barra;
  final Color colore;

  @override
  double get minExtent => barra.preferredSize.height;

  @override
  double get maxExtent => barra.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      ColoredBox(color: colore, child: barra);

  @override
  bool shouldRebuild(_SchedeFisse old) =>
      old.barra != barra || old.colore != colore;
}

/// Azioni rapide (RF_GAD_3) per un paziente attivo. Etichette brevi, che
/// vanno a capo: con testo grande nessuna esce dallo schermo.
class _AzioniRapide extends StatelessWidget {
  const _AzioniRapide({
    required this.onObiettivi,
    required this.onPiano,
    required this.onPeso,
    required this.onVisita,
    required this.onCommenta,
  });

  final VoidCallback onObiettivi;
  final VoidCallback onPiano;
  final VoidCallback onPeso;
  final VoidCallback onVisita;
  final VoidCallback onCommenta;

  @override
  Widget build(BuildContext context) {
    Widget azione(IconData icona, String testo, VoidCallback onTap, [Key? k]) =>
        _AzioneRotonda(chiave: k, icona: icona, etichetta: testo, onTap: onTap);
    // Cinque azioni in fila come pulsanti tondi; con testo molto grande
    // vanno a capo (Wrap) invece di uscire dallo schermo.
    if (MediaQuery.textScalerOf(context).scale(10) / 10 <= 1.3) {
      return Row(
        key: const Key('azioni-rapide'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final a in [
            azione(
              Icons.chat_bubble_outline,
              'Commenta',
              onCommenta,
              const Key('azione-commenta'),
            ),
            azione(
              Icons.restaurant_menu,
              'Piano',
              onPiano,
              const Key('azione-piano'),
            ),
            azione(
              Icons.track_changes_outlined,
              'Obiettivi',
              onObiettivi,
              const Key('azione-obiettivi'),
            ),
            azione(
              Icons.monitor_weight_outlined,
              'Peso',
              onPeso,
              const Key('azione-peso'),
            ),
            azione(
              Icons.event_outlined,
              'Visita',
              onVisita,
              const Key('azione-visita'),
            ),
          ])
            Expanded(child: a),
        ],
      );
    }
    return Wrap(
      key: const Key('azioni-rapide'),
      runSpacing: 4,
      children: [
        azione(
          Icons.chat_bubble_outline,
          'Commenta',
          onCommenta,
          const Key('azione-commenta'),
        ),
        azione(
          Icons.restaurant_menu,
          'Piano',
          onPiano,
          const Key('azione-piano'),
        ),
        azione(
          Icons.track_changes_outlined,
          'Obiettivi',
          onObiettivi,
          const Key('azione-obiettivi'),
        ),
        azione(
          Icons.monitor_weight_outlined,
          'Peso',
          onPeso,
          const Key('azione-peso'),
        ),
        azione(
          Icons.event_outlined,
          'Visita',
          onVisita,
          const Key('azione-visita'),
        ),
      ],
    );
  }
}

/// Azione rapida: cerchio tonale con icona e nome sotto. Area di tocco
/// ampia (tutta la colonna), feedback aptico al tocco.
class _AzioneRotonda extends StatelessWidget {
  const _AzioneRotonda({
    required this.chiave,
    required this.icona,
    required this.etichetta,
    required this.onTap,
  });

  final Key? chiave;
  final IconData icona;
  final String etichetta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    return Semantics(
      button: true,
      child: InkWell(
        key: chiave,
        borderRadius: BorderRadius.circular(Raggi.m),
        onTap: () {
          Aptico.selezione();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: c.primarioTonale,
                  shape: BoxShape.circle,
                ),
                child: Icon(icona, color: c.primario, size: 22),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  etichetta,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paziente archiviato: sola lettura, l'unica azione è Riattiva.
class _AzioniArchiviato extends StatelessWidget {
  const _AzioniArchiviato({
    required this.riattivabile,
    required this.onRiattiva,
  });

  final bool riattivabile;
  final VoidCallback onRiattiva;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        riattivabile
            ? 'Paziente archiviato: storico in sola lettura. Riattivalo per '
                  'modificare piano e obiettivi.'
            : 'Il paziente ha interrotto il collegamento: per seguirlo di '
                  'nuovo serve un nuovo invito.',
      ),
      if (riattivabile) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.unarchive_outlined),
          label: const Text('Riattiva'),
          onPressed: onRiattiva,
        ),
      ],
    ],
  );
}

/// Commenti scritti al paziente, dal più recente (RF_GC_1).
class _SezioneCommenti extends StatefulWidget {
  const _SezioneCommenti({required this.dip, required this.pazienteId});

  final Dipendenze dip;
  final String pazienteId;

  @override
  State<_SezioneCommenti> createState() => _SezioneCommentiState();
}

class _SezioneCommentiState extends State<_SezioneCommenti> {
  List<CommentoRecente>? _commenti;
  Object? _errore;

  @override
  void initState() {
    super.initState();
    widget.dip.checkIn.addListener(_carica);
    widget.dip.commenti.addListener(_carica);
    _carica();
  }

  @override
  void dispose() {
    widget.dip.checkIn.removeListener(_carica);
    widget.dip.commenti.removeListener(_carica);
    super.dispose();
  }

  Future<void> _carica() async {
    setState(() => _errore = null);
    try {
      final c = await widget.dip.checkIn.ultimiCommenti(
        widget.pazienteId,
        limite: 100,
      );
      if (mounted) setState(() => _commenti = c);
    } on ErroreOperazione catch (e) {
      if (mounted) setState(() => _errore = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final commenti = _commenti;
    if (commenti == null) {
      final e = _errore;
      if (e == null) return const CaricamentoView();
      return ErroreView(
        messaggio: e is ErroreOperazione ? e.messaggio : Testi.erroreRete,
        onRiprova: _carica,
      );
    }
    if (commenti.isEmpty) {
      return const StatoVuotoView(
        icona: Icons.chat_bubble_outline,
        titolo: 'Nessun commento',
        messaggio:
            'Apri la scheda Check-in e tocca un pasto per scrivere un '
            'commento al paziente.',
      );
    }
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return RefreshIndicator(
      onRefresh: _carica,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: commenti.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final m = commenti[i];
          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      ?m.tipo?.etichetta,
                      FormatoData.compatta(m.dataPasto),
                    ].join(' · '),
                    style: testo.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(m.testo, style: testo.bodyMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Scritto ${FormatoData.conOra(m.creatoIl)}',
                    style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Piano corrente in breve, con accesso all'editor e agli obiettivi.
class _SezionePiano extends StatefulWidget {
  const _SezionePiano({
    required this.dip,
    required this.pazienteId,
    required this.solaLettura,
    required this.onModifica,
    required this.onObiettivi,
  });

  final Dipendenze dip;
  final String pazienteId;
  final bool solaLettura;
  final VoidCallback onModifica;
  final VoidCallback onObiettivi;

  @override
  State<_SezionePiano> createState() => _SezionePianoState();
}

class _SezionePianoState extends State<_SezionePiano> {
  PianoAlimentare? _piano;
  bool _caricato = false;
  Object? _errore;

  @override
  void initState() {
    super.initState();
    widget.dip.piani.addListener(_carica);
    _carica();
  }

  @override
  void dispose() {
    widget.dip.piani.removeListener(_carica);
    super.dispose();
  }

  Future<void> _carica() async {
    setState(() => _errore = null);
    try {
      final p = await widget.dip.piani.corrente(widget.pazienteId);
      if (mounted) {
        setState(() {
          _piano = p;
          _caricato = true;
        });
      }
    } on ErroreOperazione catch (e) {
      if (mounted) setState(() => _errore = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_caricato) {
      final e = _errore;
      if (e == null) return const CaricamentoView();
      return ErroreView(
        messaggio: e is ErroreOperazione ? e.messaggio : Testi.erroreRete,
        onRiprova: _carica,
      );
    }
    final piano = _piano;
    if (piano == null) {
      return StatoVuotoView(
        icona: Icons.restaurant_menu,
        titolo: 'Nessun piano assegnato',
        messaggio: widget.solaLettura
            ? 'Il paziente non ha un piano corrente.'
            : 'Imposta gli obiettivi e il piano: il paziente potrà fare il '
                  'check-in dei pasti.',
        etichettaAzione: widget.solaLettura ? null : 'Crea il piano',
        onAzione: widget.solaLettura ? null : widget.onModifica,
      );
    }
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Versione ${piano.versione ?? 1}, in vigore dal '
          '${FormatoData.breve(piano.dataInizio)}',
          style: testo.titleMedium,
        ),
        const SizedBox(height: 8),
        for (final g in piano.giorni)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${GiorniSettimana.nome(g.giornoSettimana)}: ',
                    style: testo.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(
                    text: g.pasti.isEmpty
                        ? 'nessun pasto'
                        : g.pasti.map((p) => p.tipo.etichetta).join(', '),
                    style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
                  ),
                ],
              ),
            ),
          ),
        if (!widget.solaLettura) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Modifica piano'),
            onPressed: widget.onModifica,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.track_changes_outlined),
            label: const Text('Obiettivi'),
            onPressed: widget.onObiettivi,
          ),
        ],
      ],
    );
  }
}

/// Visite del paziente (RF_GV_3, RF_GV_7): prossima e ultima visita, finestra
/// di prenotazione e accesso al calendario per fissare una visita.
class _SezioneVisite extends StatelessWidget {
  const _SezioneVisite({
    required this.dip,
    required this.riga,
    required this.solaLettura,
    required this.onFissa,
    required this.adesso,
  });

  final Dipendenze dip;
  final RigaDashboard riga;
  final bool solaLettura;
  final VoidCallback onFissa;
  final DateTime Function() adesso;

  @override
  Widget build(BuildContext context) {
    final prossima = riga.prossimaVisita;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SchedaProssimaUltimaVisita(
          prossima: prossima,
          ultima: riga.ultimaVisita,
        ),
        if (!solaLettura) ...[
          const SizedBox(height: 16),
          FinestraPrenotazioneCard(
            dip: dip,
            pazienteId: riga.id,
            ultimaVisita: riga.ultimaVisita,
            adesso: adesso,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('fissa-visita'),
            icon: const Icon(Icons.event_available_outlined),
            label: const Text('Fissa visita'),
            onPressed: prossima == null ? onFissa : null,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('apri-calendario-paziente'),
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('Vedi nel calendario'),
            onPressed: onFissa,
          ),
          if (prossima != null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Il paziente ha già una visita futura: se ne può avere una '
                'sola alla volta. Dal calendario puoi spostarla o annullarla.',
              ),
            ),
        ],
      ],
    );
  }
}
