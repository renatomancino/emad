import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/dashboard.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/piano.dart';
import '../../domain/regole/aderenza.dart' show Semaforo;
import '../../domain/repository/pazienti_repository.dart';
import '../comuni/animazioni.dart';
import '../comuni/campanella.dart';
import '../comuni/errore_limite_dialog.dart';
import '../comuni/componenti.dart';
import '../comuni/formato_agenda.dart';
import '../comuni/formato_data.dart';
import '../comuni/semaforo_view.dart';
import '../comuni/segnaposto_page.dart';
import '../comuni/stati_view.dart';
import 'sponsor_card.dart';
import '../comuni/design.dart';

/// Filtro dell'elenco (RF_GI_6): Attivi / Archiviati / Tutti.
enum FiltroPazienti {
  attivi('Attivi'),
  archiviati('Archiviati'),
  tutti('Tutti');

  const FiltroPazienti(this.etichetta);

  final String etichetta;

  bool include(StatoPaziente stato) => switch (this) {
    FiltroPazienti.attivi => stato == StatoPaziente.attivo,
    FiltroPazienti.archiviati => stato == StatoPaziente.archiviato,
    FiltroPazienti.tutti => true,
  };
}

/// Dashboard del nutrizionista (UC_GAD_1, SC_GAD_1, RF_GAD_1, RF_GAD_2) ed
/// elenco pazienti (UC_GI_3, UC_GI_4, RF_GI_3-6): semaforo, ultimo check-in
/// e prossima visita per paziente, rossi prima, con ricerca e filtro; inviti
/// in attesa (RF_GI_8) e scheda sponsor nel Free (RF_GAD_6). Tutti i
/// pazienti arrivano con **una** richiesta (RNF_P_2).
class PazientiPage extends StatefulWidget {
  const PazientiPage({
    super.key,
    required this.dip,
    this.adesso = DateTime.now,
  });

  final Dipendenze dip;
  final DateTime Function() adesso;

  @override
  State<PazientiPage> createState() => _PazientiPageState();
}

class _PazientiPageState extends State<PazientiPage> {
  final _ricerca = TextEditingController();
  FiltroPazienti _filtro = FiltroPazienti.attivi;
  bool _caricamento = true;
  String? _errore;
  List<RigaDashboard> _righe = [];
  List<Invito> _inviti = [];
  StatoAbbonamento? _abbonamento;

  @override
  void initState() {
    super.initState();
    widget.dip.pazienti.addListener(_carica);
    widget.dip.abbonamento.addListener(_carica);
    _ricerca.addListener(() => setState(() {}));
    _carica();
  }

  @override
  void dispose() {
    widget.dip.pazienti.removeListener(_carica);
    widget.dip.abbonamento.removeListener(_carica);
    _ricerca.dispose();
    super.dispose();
  }

  Future<void> _carica() async {
    setState(() {
      _caricamento = true;
      _errore = null;
    });
    try {
      final risultati = await Future.wait([
        widget.dip.pazienti.dashboard(),
        widget.dip.pazienti.elencoInviti(),
        widget.dip.abbonamento.stato(),
      ]);
      if (!mounted) return;
      setState(() {
        _righe = risultati[0] as List<RigaDashboard>;
        _inviti = risultati[1] as List<Invito>;
        _abbonamento = risultati[2] as StatoAbbonamento;
        _caricamento = false;
      });
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() {
        _errore = e.messaggio;
        _caricamento = false;
      });
    }
  }

  void _vaiAlPiano() => context.go(Rotte.nutProfilo);

  void _mostraArchiviabili() => setState(() => _filtro = FiltroPazienti.attivi);

  Future<void> _esegui(Future<void> Function() azione, String conferma) async {
    try {
      await azione();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(conferma)));
    } on ErroreLimitePiano catch (e) {
      if (!mounted) return;
      await mostraErroreLimite(
        context,
        e,
        onCambiaPiano: _vaiAlPiano,
        onArchivia: _mostraArchiviabili,
      );
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.messaggio)));
    }
  }

  Future<void> _invita() async {
    final ab = _abbonamento;
    if (ab != null && ab.piano.limite != null) {
      // Controllo anticipato per un messaggio immediato; il database
      // ricontrolla comunque in crea_invito.
      final occupati =
          (ab.piano == PianoAbbonamento.free
              ? ab.pazientiCollegatiTotali
              : ab.pazientiAttivi) +
          ab.invitiInAttesa;
      if (occupati >= ab.piano.limite!) {
        await mostraErroreLimite(
          context,
          ErroreLimitePiano(
            ab.piano == PianoAbbonamento.free
                ? 'Hai raggiunto il limite del piano Free (1 paziente).'
                : 'Hai raggiunto il limite del piano Start (5 pazienti attivi).',
            piano: ab.piano,
          ),
          onCambiaPiano: _vaiAlPiano,
          onArchivia: _mostraArchiviabili,
        );
        return;
      }
    }
    if (mounted) context.go(Rotte.nutInvito);
  }

  Future<void> _revoca(Invito i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revocare l\'invito?'),
        content: Text('Il codice ${i.codice} non sarà più valido.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoca'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _esegui(
        () => widget.dip.pazienti.revocaInvito(i.id),
        'Invito revocato.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: IntestazioneSezione(
        titolo: 'Pazienti',
        sottotitolo: 'Elenco, filtri e inviti',
        azioni: [
          Campanella(
            repository: widget.dip.notifiche,
            rotta: Rotte.nutNotifiche,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'invita-paziente',
        onPressed: _caricamento ? null : _invita,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Invita'),
      ),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    if (_caricamento && _abbonamento == null) return const CaricamentoView();
    if (_errore != null) {
      return ErroreView(messaggio: _errore!, onRiprova: _carica);
    }

    final q = _ricerca.text.trim().toLowerCase();
    final adesso = widget.adesso();
    // Rossi prima, poi gialli, senza dati e verdi; gli archiviati in fondo
    // e senza semaforo.
    final visibili = ordinaDashboard([
      for (final r in _righe)
        if (r.stato != StatoPaziente.invitato &&
            _filtro.include(r.stato) &&
            (q.isEmpty || r.nome.toLowerCase().contains(q)))
          r,
    ], adesso);
    final inAttesa = _inviti
        .where((i) => i.statoEffettivo(adesso) == StatoInvito.creato)
        .toList();
    final nessunPaziente = _righe.every(
      (p) => p.stato == StatoPaziente.invitato,
    );

    return RefreshIndicator(
      onRefresh: _carica,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (_abbonamento?.piano == PianoAbbonamento.free) ...[
            const SponsorCard(),
            const SizedBox(height: 16),
          ],
          if (!nessunPaziente) ...[
            _RiepilogoTriage(
              attivi: [
                for (final r in _righe)
                  if (r.stato == StatoPaziente.attivo) r.semaforoAl(adesso),
              ],
            ),
            const SizedBox(height: 16),
          ],
          SelettorePillole<FiltroPazienti>(
            opzioni: [
              for (final f in FiltroPazienti.values)
                OpzioneSelettore(f, f.etichetta),
            ],
            selezionato: _filtro,
            onCambiato: (f) => setState(() => _filtro = f),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ricerca,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cerca per nome',
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            key: const Key('spiegazione-semaforo'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => mostraSpiegazioneSemaforo(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 18,
                    color: context.colori.testoSecondario,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      TestiSemaforo.avviso,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: context.colori.testoSecondario),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (nessunPaziente)
            StatoVuotoView(
              icona: Icons.group_add_outlined,
              titolo: 'Nessun paziente',
              messaggio: 'Invita il tuo primo paziente: riceverà un codice da inserire nell\'app.',
              etichettaAzione: 'Invita un paziente',
              onAzione: _invita,
            )
          else if (visibili.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nessun paziente con questo filtro.',
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final (i, r) in visibili.indexed) ...[
              _RigaPaziente(
                riga: r,
                oggi: adesso,
                // Dettaglio con check-in, andamento, commenti, piano, visite e
                // azioni rapide (UC_GAD_2).
                onTap: () =>
                    context.push(Rotte.nutDettaglio(r.id), extra: r.nome),
              ).entrata(context, i),
              const SizedBox(height: 8),
            ],
          if (inAttesa.isNotEmpty) ...[
            const SizedBox(height: 16),
            const TitoloSezione('Inviti in attesa'),
            for (final i in inAttesa) ...[
              RigaElenco(
                leading: const IconaTonale(
                  icona: Icons.mail_outline,
                  dimensione: 40,
                ),
                titolo: '${i.nome ?? 'Nuovo paziente'} · ${i.codice}',
                sottotitolo: 'Scade il ${_data(i.scadenza)}',
                trailing: TextButton(
                  onPressed: () => _revoca(i),
                  child: const Text('Revoca'),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

String _data(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class _RigaPaziente extends StatelessWidget {
  const _RigaPaziente({
    required this.riga,
    required this.oggi,
    required this.onTap,
  });

  final RigaDashboard riga;
  final DateTime oggi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final archiviato = riga.stato == StatoPaziente.archiviato;
    final c = context.colori;
    final ultimo = riga.ultimoCheckIn;
    final visita = riga.prossimaVisita;
    return RigaElenco(
      key: Key('paziente-${riga.id}'),
      onTap: onTap,
      // Anello del colore del semaforo: ripete la pillola a destra, che
      // resta l'informazione con testo e icona (RNF_U_3).
      leading: AvatarIniziali(
        nome: riga.nome,
        dimensione: 44,
        anello: archiviato ? c.bordo : riga.semaforoAl(oggi).colore(context),
      ),
      titolo: riga.nome,
      sottotitolo: [
        ultimo == null
            ? 'Nessun check-in'
            : 'Ultimo check-in: ${FormatoData.relativa(ultimo, oggi)}',
        if (!archiviato)
          visita == null
              ? 'Nessuna visita fissata'
              : 'Visita: ${FormatoAgenda.conOra(visita)}',
      ].join('\n'),
      // Gli archiviati restano fuori dal semaforo (scheda: "fuori dal
      // semaforo di default").
      trailing: archiviato
          ? const EtichettaStato(testo: 'Archiviato', tono: TonoStato.neutro)
          : PillolaSemaforo(
              semaforo: riga.semaforoAl(oggi),
              media: riga.media3Giorni,
            ),
    );
  }
}

/// Riepilogo del triage in cima alla dashboard: quanti pazienti attivi per
/// colore del semaforo, con icona e nome (mai solo il colore). È un
/// indicatore di attenzione, non una misura clinica (RF_GAD_2).
class _RiepilogoTriage extends StatelessWidget {
  const _RiepilogoTriage({required this.attivi});

  final List<Semaforo> attivi;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final testo = Theme.of(context).textTheme;
    int quanti(Semaforo s) => attivi.where((a) => a == s).length;
    final daGuardare = quanti(Semaforo.rosso) + quanti(Semaforo.giallo);
    return SchedaEroe(
      key: const Key('riepilogo-triage'),
      padding: const EdgeInsets.all(Spazi.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            daGuardare == 0
                ? 'Tutti i pazienti sono in linea'
                : daGuardare == 1
                ? '1 paziente da guardare oggi'
                : '$daGuardare pazienti da guardare oggi',
            style: testo.titleMedium?.copyWith(color: c.sullEroe),
          ),
          const SizedBox(height: 2),
          Text(
            '${attivi.length} attivi · media degli ultimi 3 giorni',
            style: testo.bodySmall?.copyWith(
              color: c.sullEroe.withValues(alpha: 0.82),
            ),
          ),
          const SizedBox(height: Spazi.m),
          LayoutBuilder(
            builder: (context, vincoli) {
              // Quattro riquadri in fila; con testo molto grande due per riga.
              final perRiga =
                  MediaQuery.textScalerOf(context).scale(10) / 10 > 1.3 ? 2 : 4;
              // Al primo layout maxWidth può valere 0: senza il limite a 0 la
              // larghezza diventa negativa e SizedBox lancia un'eccezione.
              final larghezza =
                  ((vincoli.maxWidth - 6 * (perRiga - 1)) / perRiga).clamp(
                    0.0,
                    double.infinity,
                  );
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (s, etichetta) in const [
                    (Semaforo.rosso, 'rossi'),
                    (Semaforo.giallo, 'gialli'),
                    (Semaforo.verde, 'verdi'),
                    (Semaforo.nessunDato, 'senza dati'),
                  ])
                    SizedBox(
                      width: larghezza,
                      child: MergeSemantics(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: c.superficie,
                            borderRadius: BorderRadius.circular(Raggi.m),
                          ),
                          child: Column(
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      s.icona,
                                      size: 16,
                                      color: s.colore(context),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${quanti(s)}',
                                      style: testo.titleLarge,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                etichetta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: testo.labelSmall?.copyWith(
                                  color: c.testoSecondario,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
