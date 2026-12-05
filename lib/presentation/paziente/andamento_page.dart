import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/misura_peso.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/regole/andamento.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/campanella.dart';
import '../comuni/commento_view.dart';
import '../comuni/componenti.dart';
import '../comuni/formato_data.dart';
import '../comuni/grafici_andamento.dart';
import '../comuni/registra_peso_sheet.dart';
import '../comuni/segnaposto_page.dart' show IntestazioneSezione;
import '../comuni/stati_view.dart';
import '../nutrizionista/alimenti/ricerca_alimento.dart' show formattaValore;
import 'commenti_page.dart' show riferimentoCommento;
import '../comuni/design.dart';

/// Testi della sezione Andamento (in un punto solo, così i test li trovano).
abstract final class TestiAndamento {
  static const sottotitolo = 'Peso, aderenza e commenti';
  static const senzaPeso = 'Nessun peso registrato. Tocca "Registra peso".';

  /// In sola lettura (paziente archiviato) il pulsante non c'è.
  static const senzaPesoSolaLettura = 'Nessun peso registrato.';

  /// Nessun check-in in assoluto: niente "0%", che sembrerebbe un dato.
  static const senzaCheckIn =
      'Ancora nessun check-in: l\'aderenza comparirà '
      'con i primi pasti segnati.';
  static const pochiGiorni =
      'Servono almeno 7 giorni di check-in per confrontare le settimane.';
  static const senzaCommenti = 'Nessun commento del nutrizionista per ora.';
  static const commenti = 'Commenti';
  static const aggiornamentoFallito =
      'Aggiornamento non riuscito: vedi gli ultimi dati scaricati.';
  static const storico = 'Storico dei check-in';
}

/// Dati letti per la sezione (una lettura per ogni repository).
class _Dati {
  const _Dati({
    required this.pesi,
    required this.giorni,
    required this.commenti,
    required this.piano,
    required this.inizioPiano,
  });

  final List<MisuraPeso> pesi;
  final List<GiornoStorico> giorni;
  final List<CommentoRecente> commenti;
  final PianoAlimentare? piano;
  final DateTime? inizioPiano;
}

/// Sezione Andamento (UC_GM_1, UC_GM_2, SC_GM_1, SC_GM_2, RF_GM_1, RF_GM_2,
/// RF_GM_4, NP_1_PAZ).
///
/// Riepilogo (peso attuale e variazione dall'inizio, aderenza dell'ultima
/// settimana rispetto alla precedente, ultimi commenti), "Registra peso",
/// grafici di peso e aderenza con il periodo, e accesso allo storico.
///
/// Con [pazienteId] è la stessa schermata per il **nutrizionista**, che la
/// apre dall'elenco pazienti e registra il peso durante la visita (RF_GM_1):
/// cambia solo l'intestazione e manca la voce Storico (è del paziente).
class AndamentoPage extends StatefulWidget {
  const AndamentoPage({
    super.key,
    required this.dip,
    this.pazienteId,
    this.nomePaziente,
    this.adesso = DateTime.now,
    this.incorporata = false,
    this.solaLettura = false,
  });

  /// Senza Scaffold né barra: scheda Andamento del dettaglio paziente
  /// (UC_GAD_2), con gli stessi grafici.
  final bool incorporata;

  /// Paziente archiviato: niente "Registra peso" (solo consultazione).
  final bool solaLettura;

  final Dipendenze dip;

  /// `null` = il paziente collegato (sezione della sua app).
  final String? pazienteId;
  final String? nomePaziente;
  final DateTime Function() adesso;

  bool get perNutrizionista => pazienteId != null;

  @override
  State<AndamentoPage> createState() => _AndamentoPageState();
}

class _AndamentoPageState extends State<AndamentoPage> {
  String? _pazienteId;
  _Dati? _dati;
  Object? _errore;
  PeriodoGrafico _periodo = PeriodoGrafico.quattroSettimane;
  int _richiesta = 0;

  @override
  void initState() {
    super.initState();
    _pazienteId = widget.pazienteId;
    // Nuovi check-in, pesi o piani: la sezione si aggiorna da sola.
    widget.dip.misure.addListener(_aggiornaInSilenzio);
    widget.dip.checkIn.addListener(_aggiornaInSilenzio);
    widget.dip.piani.addListener(_aggiornaInSilenzio);
    // Commenti segnati letti (schermata Commenti): via l'evidenza "Nuovo".
    widget.dip.commenti.addListener(_aggiornaInSilenzio);
    _carica();
  }

  @override
  void dispose() {
    widget.dip.misure.removeListener(_aggiornaInSilenzio);
    widget.dip.checkIn.removeListener(_aggiornaInSilenzio);
    widget.dip.piani.removeListener(_aggiornaInSilenzio);
    widget.dip.commenti.removeListener(_aggiornaInSilenzio);
    super.dispose();
  }

  void _aggiornaInSilenzio() => unawaited(_carica());

  DateTime get _oggi => soloData(widget.adesso());

  Future<void> _carica() async {
    final numero = ++_richiesta;
    if (_dati == null && _errore != null) setState(() => _errore = null);
    final dip = widget.dip;
    try {
      final id = _pazienteId ?? await dip.collegamento.mioPazienteId();
      _Dati dati;
      if (id == null) {
        dati = const _Dati(
          pesi: [],
          giorni: [],
          commenti: [],
          piano: null,
          inizioPiano: null,
        );
      } else {
        final r = await Future.wait<Object?>([
          dip.misure.pesi(id),
          dip.piani.versioni(id),
          dip.piani.corrente(id),
          dip.checkIn.ultimiCommenti(id),
        ]);
        final versioni = r[1] as List<VersionePiano>;
        final inizi = [
          for (final v in versioni)
            if (v.dataInizio != null) soloData(v.dataInizio!),
        ]..sort();
        final inizioPiano = inizi.isEmpty ? null : inizi.first;
        // Check-in dell'ultimo anno (una lettura): il periodo dei grafici
        // poi filtra solo, senza altre richieste.
        final dal = _oggi.subtract(const Duration(days: 365));
        final giorni = await dip.checkIn.giorni(id, dal: dal, al: _oggi);
        dati = _Dati(
          pesi: r[0] as List<MisuraPeso>,
          giorni: giorni,
          commenti: r[3] as List<CommentoRecente>,
          piano: r[2] as PianoAlimentare?,
          inizioPiano: inizioPiano,
        );
      }
      if (!mounted || numero != _richiesta) return;
      setState(() {
        _pazienteId = id;
        _dati = dati;
        _errore = null;
      });
    } catch (e) {
      if (!mounted || numero != _richiesta) return;
      if (_dati != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(TestiAndamento.aggiornamentoFallito)),
          );
      } else {
        setState(() => _errore = e);
      }
    }
  }

  /// Nuovi tra gli ultimi commenti (il conteggio completo è sul badge).
  int _nonLetti(_Dati d) => d.commenti.where((m) => m.nonLetto).length;

  Future<void> _registraPeso() async {
    final id = _pazienteId;
    if (id == null) return;
    final salvata = await registraPeso(
      context,
      repository: widget.dip.misure,
      pazienteId: id,
      adesso: widget.adesso(),
    );
    if (salvata == null || !mounted) return;
    Aptico.conferma();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Peso salvato: ${formattaValore(salvata.valoreKg)} kg.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final nome = widget.nomePaziente;
    if (widget.incorporata) return _corpo();
    return Scaffold(
      appBar: widget.perNutrizionista
          ? AppBar(
              title: Text(nome == null ? 'Andamento' : 'Andamento di $nome'),
            )
          : IntestazioneSezione(
              titolo: Testi.andamento,
              sottotitolo: TestiAndamento.sottotitolo,
              azioni: [
                Campanella(
                  repository: widget.dip.notifiche,
                  rotta: Rotte.pazienteNotifiche,
                ),
                IconButton(
                  tooltip: Testi.profilo,
                  icon: const Icon(Icons.account_circle_outlined),
                  onPressed: () => context.push(Rotte.pazienteProfilo),
                ),
              ],
            ),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    final dati = _dati;
    if (dati == null) {
      final errore = _errore;
      if (errore == null) return const CaricamentoView();
      return ErroreView(
        messaggio: errore is ErroreOperazione
            ? errore.messaggio
            : Testi.erroreRete,
        onRiprova: _carica,
      );
    }
    final testo = Theme.of(context).textTheme;
    final ieri = _oggi.subtract(const Duration(days: 1));
    final piano = dati.piano;
    // Indici giornalieri fino a ieri (oggi è ancora in corso), con la
    // funzione unica di aderenza.
    // Inizio del percorso: il primo tra inizio del piano, primo check-in e
    // primo peso.
    final primoCheckIn = dati.giorni.isEmpty
        ? null
        : dati.giorni
              .map((g) => g.data)
              .reduce((a, b) => a.isBefore(b) ? a : b);
    final inizioPeso = dati.pesi.isEmpty ? null : dati.pesi.first.data;
    final inizioTutto = [
      ?dati.inizioPiano,
      ?primoCheckIn,
      ?inizioPeso,
    ].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final dalIndici = [
      ?dati.inizioPiano,
      ?primoCheckIn,
      _oggi.subtract(const Duration(days: 14)),
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    final indici = indiciGiornalieri(
      giorni: dati.giorni,
      dal: dalIndici,
      al: ieri,
      inizioPiano: dati.inizioPiano,
      pastiPrevisti: (g) => [
        for (final p in piano?.giorno(g)?.pasti ?? const <PastoPiano>[])
          p.chiave,
      ],
    );
    final confronto = confrontoSettimane(indici, _oggi);
    final giorniDati = giorniConCheckIn(dati.giorni);
    final dal = _periodo.dal(_oggi, inizio: inizioTutto);
    final settimane = aderenzaSettimanale(
      indici,
      dal: dal.isAfter(ieri) ? ieri : dal,
      al: ieri,
    );
    return RefreshIndicator(
      onRefresh: _carica,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _Riepilogo(
            variazione: variazionePeso(dati.pesi),
            confronto: confronto,
            giorniDati: giorniDati,
            solaLettura: widget.solaLettura,
          ),
          const SizedBox(height: 12),
          if (!widget.solaLettura) ...[
            FilledButton.icon(
              key: const Key('registra-peso'),
              onPressed: _pazienteId == null ? null : _registraPeso,
              icon: const Icon(Icons.monitor_weight_outlined),
              label: const Text('Registra peso'),
            ),
            const SizedBox(height: 16),
          ],
          SelettorePillole<PeriodoGrafico>(
            opzioni: [
              for (final p in PeriodoGrafico.values)
                OpzioneSelettore(p, p.etichetta),
            ],
            selezionato: _periodo,
            onCambiato: (p) => setState(() => _periodo = p),
          ),
          const SizedBox(height: 12),
          _CardGrafico(
            titolo: 'Peso',
            child: GraficoPeso(misure: dati.pesi, dal: dal, al: _oggi),
          ),
          const SizedBox(height: 12),
          _CardGrafico(
            titolo: 'Aderenza per settimana',
            child: GraficoAderenza(
              settimane: settimane,
              giorniConDati: giorniDati,
            ),
          ),
          const SizedBox(height: 12),
          _CardGrafico(
            titolo: 'Ultimi commenti',
            child: dati.commenti.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      TestiAndamento.senzaCommenti,
                      style: testo.bodyMedium?.copyWith(
                        color: context.colori.testoSecondario,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, m) in dati.commenti.indexed)
                        // Chiave unica tra fratelli; dentro, quella dei test.
                        KeyedSubtree(
                          key: ValueKey(m.id ?? i),
                          child: CommentoView(
                            key: const Key('commento-andamento'),
                            testo: m.testo,
                            riferimento: riferimentoCommento(m),
                            autore: widget.perNutrizionista
                                ? 'Tu'
                                : 'Il tuo nutrizionista',
                            nuovo: !widget.perNutrizionista && m.nonLetto,
                          ),
                        ),
                    ],
                  ),
          ),
          if (!widget.perNutrizionista) ...[
            const SizedBox(height: 12),
            GruppoVoci(
              voci: [
                VoceGruppo(
                  key: const Key('apri-commenti'),
                  icona: Icons.chat_bubble_outline,
                  titolo: TestiAndamento.commenti,
                  sottotitolo: _nonLetti(dati) > 0
                      ? '${_nonLetti(dati)} nuovi'
                      : 'Tutti i commenti del nutrizionista',
                  sfondo: _nonLetti(dati) > 0
                      ? context.colori.accentoTonale
                      : null,
                  colore: _nonLetti(dati) > 0 ? context.colori.accento : null,
                  onTap: () => context.push(Rotte.pazienteCommenti),
                ),
                VoceGruppo(
                  key: const Key('apri-storico'),
                  icona: Icons.history,
                  titolo: TestiAndamento.storico,
                  sottotitolo: 'Come sono andati i giorni passati',
                  onTap: () => context.push(Rotte.pazienteStorico),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Card del riepilogo (RF_GM_4): peso e confronto delle settimane.
class _Riepilogo extends StatelessWidget {
  const _Riepilogo({
    required this.variazione,
    required this.confronto,
    required this.giorniDati,
    this.solaLettura = false,
  });

  final VariazionePeso? variazione;
  final ConfrontoAderenza confronto;
  final int giorniDati;

  /// Senza "Registra peso": il testo non lo nomina.
  final bool solaLettura;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final v = variazione;
    final ultima = confronto.ultima;
    final tendenza = confronto.tendenza;
    final d = confronto.differenzaPunti;
    final (icona, colore) = switch (tendenza) {
      Tendenza.meglio => (Icons.trending_up, c.semaforoVerde),
      Tendenza.peggio => (Icons.trending_down, c.semaforoRosso),
      Tendenza.stabile => (Icons.trending_flat, c.testoSecondario),
      null => (Icons.remove, c.testoSecondario),
    };
    final chiaro = c.sullEroe;
    final secondario = chiaro.withValues(alpha: 0.82);
    final etichetta = testo.labelLarge?.copyWith(color: secondario);
    final valoreGrande = testo.headlineMedium?.copyWith(color: chiaro);
    final nota = testo.bodySmall?.copyWith(color: secondario);
    final peso = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.monitor_weight_outlined, size: 18, color: secondario),
            const SizedBox(width: 6),
            Flexible(child: Text('Peso attuale', style: etichetta)),
          ],
        ),
        const SizedBox(height: 6),
        if (v == null)
          Text(
            solaLettura
                ? TestiAndamento.senzaPesoSolaLettura
                : TestiAndamento.senzaPeso,
            style: testo.bodyMedium?.copyWith(color: chiaro),
          )
        else ...[
          Text(
            '${formattaValore(v.attuale.valoreKg)} kg',
            key: const Key('peso-attuale'),
            style: valoreGrande,
          ),
          const SizedBox(height: 2),
          Text(
            v.sola
                ? 'Prima misura, del ${FormatoData.breve(v.attuale.data)}'
                : '${v.differenzaKg > 0 ? '+' : ''}'
                      '${formattaValore(v.differenzaKg)} kg dall\'inizio '
                      '(dal ${FormatoData.breve(v.iniziale.data)})',
            key: const Key('variazione-peso'),
            style: nota,
          ),
        ],
      ],
    );
    final aderenza = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.insights_outlined, size: 18, color: secondario),
            const SizedBox(width: 6),
            Flexible(child: Text('Aderenza 7 giorni', style: etichetta)),
          ],
        ),
        const SizedBox(height: 6),
        if (giorniDati == 0)
          // Nessun check-in mai: lo 0% calcolato sui giorni del piano
          // confonderebbe (la dashboard qui dice "Nessun dato").
          Text(
            TestiAndamento.senzaCheckIn,
            key: const Key('aderenza-senza-check-in'),
            style: testo.bodyMedium?.copyWith(color: chiaro),
          )
        else if (ultima == null)
          Text(
            TestiAndamento.pochiGiorni,
            style: testo.bodyMedium?.copyWith(color: chiaro),
          )
        else ...[
          Row(
            children: [
              Text(
                '${(ultima * 100).round()}%',
                key: const Key('aderenza-ultima'),
                style: valoreGrande,
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: chiaro,
                  shape: BoxShape.circle,
                ),
                child: Icon(icona, color: colore, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            giorniDati < 7 || d == null
                ? TestiAndamento.pochiGiorni
                : '${d > 0 ? '+' : ''}$d punti rispetto alla settimana '
                      'precedente (${(confronto.precedente! * 100).round()}%)',
            key: const Key('confronto-settimane'),
            style: nota,
          ),
        ],
      ],
    );
    final impilato = MediaQuery.textScalerOf(context).scale(10) / 10 > 1.3;
    return SchedaEroe(
      key: const Key('riepilogo-andamento'),
      child: impilato
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                peso,
                Divider(height: 28, color: chiaro.withValues(alpha: 0.2)),
                aderenza,
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: peso),
                  VerticalDivider(
                    width: 28,
                    color: chiaro.withValues(alpha: 0.2),
                  ),
                  Expanded(child: aderenza),
                ],
              ),
            ),
    );
  }
}

/// Card con titolo che contiene un grafico o un elenco.
class _CardGrafico extends StatelessWidget {
  const _CardGrafico({required this.titolo, required this.child});

  final String titolo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titolo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
