import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/obiettivi.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/regole/calcoli_piano.dart';
import '../../domain/regole/check_in.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/campanella.dart';
import '../comuni/componenti.dart';
import '../comuni/controlli.dart';
import '../comuni/design.dart';
import '../comuni/formato_data.dart';
import '../comuni/segnaposto_page.dart' show IntestazioneSezione;
import '../comuni/stati_view.dart';
import '../nutrizionista/alimenti/ricerca_alimento.dart' show formattaValore;
import 'check_in_sheet.dart';
import 'check_in_stile.dart';
import 'pasto_extra_sheet.dart';

/// Testi della sezione Oggi (in un punto solo, così i test li ritrovano).
abstract final class TestiOggi {
  static const senzaPianoTitolo =
      'Il tuo nutrizionista sta preparando il piano';
  static const senzaPianoMessaggio =
      'Appena il piano sarà pronto, qui vedrai i pasti di oggi e potrai '
      'segnarli con un tocco. Tira verso il basso per controllare.';
  static const senzaPastiTitolo = 'Nessun pasto previsto';
  static const senzaPastiMessaggio =
      'Il tuo piano non prevede pasti per questo giorno.';
  static const nonSalvato = 'Check-in non salvato.';
  static const aggiornamentoFallito =
      'Aggiornamento non riuscito: vedi gli ultimi dati scaricati.';
  static const ieri = 'Ieri';
  static const oggi = 'Oggi';
}

/// Giorno mostrato: oggi, oppure ieri per segnare o correggere un pasto
/// entro il giorno successivo (RF_GD_3, [giorniCorrezioneCheckIn]).
enum _Giorno { ieri, oggi }

/// Sezione Oggi del paziente: check-in dei pasti previsti (UC_GD_1, SD_1,
/// RF_GD_1–RF_GD_4, RNF_U_1, RNF_A_1).
///
/// - Seguito: 1 tocco. Alternativa: 2 tocchi (si sceglie tra quelle del
///   piano). Fuori piano: nota breve. Saltato: tocco + conferma con nota
///   facoltativa (UC_GD_1, passo 3.7). Mai più di 3 tocchi.
/// - Un check-in risulta registrato **solo dopo la conferma del server**: se
///   l'invio fallisce la scelta resta in sospeso sul pasto, con l'avviso e
///   "Riprova" (RNF_A_1); non si perde e non si invia due volte.
/// - Toccare un pasto già segnato lo corregge, oggi e il giorno dopo.
class OggiPage extends StatefulWidget {
  const OggiPage({super.key, required this.dip, this.adesso = DateTime.now});

  final Dipendenze dip;

  /// Orologio: decide "oggi" e la finestra di correzione; i test lo fissano.
  final DateTime Function() adesso;

  @override
  State<OggiPage> createState() => _OggiPageState();
}

class _OggiPageState extends State<OggiPage> {
  /// Id della riga `pazienti` (non l'id utente), letto una volta.
  String? _pazienteId;
  PianoAlimentare? _piano;
  Obiettivi? _obiettivi;
  _Giorno _giorno = _Giorno.oggi;

  /// Check-in confermati dal server per il giorno mostrato, per pasto.
  Map<String, CheckIn> _registrati = {};

  /// Pasti extra del giorno mostrato (RF_GD_6): fuori dal punteggio.
  List<PastoExtra> _extra = const [];

  /// Scelte non salvate (invio fallito), per pasto: restano finché il
  /// paziente non riprova o sceglie altro.
  final Map<String, CheckIn> _inSospeso = {};

  /// Messaggio dell'ultimo invio fallito, per pasto.
  final Map<String, String> _erroreInvio = {};

  /// Pasti con un invio in corso: niente doppio invio.
  final Set<String> _inCorso = {};

  bool _caricato = false;
  Object? _errore;

  /// Numero dell'ultima lettura: le risposte superate si scartano.
  int _richiesta = 0;

  @override
  void initState() {
    super.initState();
    // Nuova versione del piano o nuovi obiettivi: la pagina si aggiorna.
    widget.dip.piani.addListener(_aggiornaInSilenzio);
    widget.dip.obiettivi.addListener(_aggiornaInSilenzio);
    _carica();
  }

  @override
  void dispose() {
    widget.dip.piani.removeListener(_aggiornaInSilenzio);
    widget.dip.obiettivi.removeListener(_aggiornaInSilenzio);
    super.dispose();
  }

  void _aggiornaInSilenzio() => unawaited(_carica());

  DateTime get _oggi => soloData(widget.adesso());

  /// Data del giorno mostrato.
  DateTime get _data =>
      _giorno == _Giorno.oggi ? _oggi : _oggi.subtract(const Duration(days: 1));

  GiornoPiano? get _giornoPiano => _piano?.giorno(_data.weekday);

  /// Legge piano corrente, obiettivi e check-in del giorno mostrato.
  Future<void> _carica() async {
    final numero = ++_richiesta;
    if (!_caricato && _errore != null) setState(() => _errore = null);
    final dip = widget.dip;
    final data = _data;
    try {
      final id = _pazienteId ?? await dip.collegamento.mioPazienteId();
      PianoAlimentare? piano;
      Obiettivi? obiettivi;
      var checkIn = const <CheckIn>[];
      var extra = const <PastoExtra>[];
      if (id != null) {
        // Letture indipendenti: in parallelo.
        final r = await Future.wait<Object?>([
          dip.piani.corrente(id),
          dip.obiettivi.corrente(id),
          dip.checkIn.delGiorno(id, data),
          dip.checkIn.extraDelGiorno(id, data),
        ]);
        piano = r[0] as PianoAlimentare?;
        obiettivi = r[1] as Obiettivi?;
        checkIn = r[2] as List<CheckIn>;
        extra = r[3] as List<PastoExtra>;
      }
      if (!mounted || numero != _richiesta) return;
      setState(() {
        _pazienteId = id;
        _piano = piano;
        _obiettivi = obiettivi;
        _registrati = {for (final c in checkIn) c.pastoId: c};
        _extra = extra;
        _caricato = true;
        _errore = null;
      });
    } catch (e) {
      if (!mounted || numero != _richiesta) return;
      if (_caricato) {
        _avvisa(TestiOggi.aggiornamentoFallito);
      } else {
        setState(() => _errore = e);
      }
    }
  }

  void _avvisa(String testo) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(testo)));
  }

  void _cambiaGiorno(_Giorno g) {
    if (g == _giorno) return;
    setState(() {
      _giorno = g;
      _registrati = {};
      _extra = const [];
    });
    _carica();
  }

  // ------------------------------------------------------------- check-in

  /// Il paziente ha toccato uno stato su [pasto].
  Future<void> _scegli(PastoPiano pasto, StatoCheckIn stato) async {
    if (_inCorso.contains(pasto.chiave)) return;
    final data = _data;
    CheckIn crea({String? alternativaId, String? etichetta, String? nota}) =>
        CheckIn(
          pastoId: pasto.chiave,
          data: data,
          stato: stato,
          alternativaId: alternativaId,
          etichetta: etichetta,
          nota: nota,
        );
    final CheckIn? scelta;
    switch (stato) {
      case StatoCheckIn.seguito:
        scelta = crea();
      case StatoCheckIn.alternativa:
        final id = await scegliAlternativa(context, pasto);
        scelta = id == null ? null : crea(alternativaId: id);
      case StatoCheckIn.fuoriPiano:
        final precedente = _registrati[pasto.chiave];
        final n = await scegliFuoriPiano(
          context,
          pasto,
          iniziale: precedente?.stato == StatoCheckIn.fuoriPiano
              ? SceltaNota(
                  etichetta: precedente!.etichetta,
                  nota: precedente.nota,
                )
              : null,
        );
        scelta = n == null ? null : crea(etichetta: n.etichetta, nota: n.nota);
      case StatoCheckIn.saltato:
        final n = await confermaSaltato(context, pasto);
        scelta = n == null ? null : crea(nota: n.nota);
    }
    if (scelta == null || !mounted) return;
    await _invia(pasto, scelta);
  }

  /// Invia [scelta] e aspetta la conferma del server (SD_1).
  Future<void> _invia(PastoPiano pasto, CheckIn scelta) async {
    final chiave = pasto.chiave;
    final id = _pazienteId;
    if (id == null || _inCorso.contains(chiave)) return;
    final attuale = _registrati[chiave];
    // Correzione identica a ciò che è già salvato: nulla da inviare.
    if (attuale != null && attuale.stessaScelta(scelta)) {
      setState(() {
        _inSospeso.remove(chiave);
        _erroreInvio.remove(chiave);
      });
      return;
    }
    setState(() {
      _inCorso.add(chiave);
      _erroreInvio.remove(chiave);
    });
    try {
      final salvato = await widget.dip.checkIn.registra(id, scelta);
      if (!mounted) return;
      setState(() {
        // Solo adesso il pasto risulta segnato.
        if (soloData(salvato.data) == _data) _registrati[chiave] = salvato;
        _inSospeso.remove(chiave);
      });
      Aptico.conferma();
      _avvisa(
        '${pasto.tipo.etichetta}: ${salvato.stato.etichetta.toLowerCase()}, salvato.',
      );
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.codice == 'correzione_scaduta') {
          // Oltre il termine riprovare non serve (UC_GD_1, flusso 3.11).
          _inSospeso.remove(chiave);
          _erroreInvio[chiave] = e.messaggio;
        } else {
          _inSospeso[chiave] = scelta;
          _erroreInvio[chiave] = '${TestiOggi.nonSalvato} ${e.messaggio}';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inSospeso[chiave] = scelta;
        _erroreInvio[chiave] = '${TestiOggi.nonSalvato} ${Testi.erroreRete}';
      });
    } finally {
      if (mounted) setState(() => _inCorso.remove(chiave));
    }
  }

  /// "+ Pasto extra" (UC_GD_2): il foglio salva da sé e resta aperto se
  /// l'invio fallisce; qui si aggiunge all'elenco solo quello confermato.
  Future<void> _pastoExtra() async {
    final id = _pazienteId;
    if (id == null) return;
    final data = _data;
    final salvato = await segnalaPastoExtra(
      context,
      data: data,
      adesso: widget.adesso(),
      salva: (e) => widget.dip.checkIn.registraExtra(id, e),
    );
    if (salvato == null || !mounted) return;
    setState(() {
      if (soloData(salvato.data) == _data) _extra = [..._extra, salvato];
    });
    _avvisa('Pasto extra salvato.');
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: IntestazioneSezione(
        titolo: Testi.oggi,
        sottotitolo: FormatoData.lunga(_data),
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
    if (!_caricato) {
      final errore = _errore;
      if (errore == null) return const CaricamentoView();
      return ErroreView(
        messaggio: errore is ErroreOperazione
            ? errore.messaggio
            : Testi.erroreRete,
        onRiprova: _carica,
      );
    }
    final piano = _piano;
    final giorno = _giornoPiano;
    final pasti = giorno?.pasti ?? const <PastoPiano>[];
    final modificabile = checkInModificabile(_data, widget.adesso());
    return RefreshIndicator(
      onRefresh: _carica,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (piano == null)
            const _Vuoto(
              chiave: Key('oggi-senza-piano'),
              icona: Icons.hourglass_top_outlined,
              titolo: TestiOggi.senzaPianoTitolo,
              messaggio: TestiOggi.senzaPianoMessaggio,
            )
          else ...[
            SelettorePillole<_Giorno>(
              opzioni: const [
                OpzioneSelettore(_Giorno.ieri, TestiOggi.ieri),
                OpzioneSelettore(_Giorno.oggi, TestiOggi.oggi),
              ],
              selezionato: _giorno,
              onCambiato: _cambiaGiorno,
            ),
            const SizedBox(height: 12),
            if (pasti.isEmpty)
              const _Vuoto(
                chiave: Key('oggi-senza-pasti'),
                icona: Icons.event_available_outlined,
                titolo: TestiOggi.senzaPastiTitolo,
                messaggio: TestiOggi.senzaPastiMessaggio,
              )
            else ...[
              _Riepilogo(
                giorno: giorno!,
                registrati: _registrati,
                obiettivi: _obiettivi,
                ieri: _giorno == _Giorno.ieri,
              ),
              for (final p in pasti) ...[
                const SizedBox(height: 12),
                _PastoCheckIn(
                  key: Key('pasto-${p.chiave}'),
                  pasto: p,
                  registrato: _registrati[p.chiave],
                  inSospeso: _inSospeso[p.chiave],
                  errore: _erroreInvio[p.chiave],
                  inCorso: _inCorso.contains(p.chiave),
                  modificabile: modificabile,
                  onScegli: (s) => _scegli(p, s),
                  onRiprova: _inSospeso[p.chiave] == null
                      ? null
                      : () => _invia(p, _inSospeso[p.chiave]!),
                ),
              ],
            ],
            const SizedBox(height: 16),
            _PastiExtra(
              extra: _extra,
              abilitato: modificabile,
              onAggiungi: _pastoExtra,
            ),
          ],
        ],
      ),
    );
  }
}

/// Stato vuoto dentro l'elenco (così il "tira per aggiornare" funziona).
class _Vuoto extends StatelessWidget {
  const _Vuoto({
    required this.chiave,
    required this.icona,
    required this.titolo,
    required this.messaggio,
  });

  final Key chiave;
  final IconData icona;
  final String titolo;
  final String messaggio;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    return Padding(
      key: chiave,
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          IllustrazioneVuota(icona: icona),
          const SizedBox(height: Spazi.xxl),
          Text(titolo, textAlign: TextAlign.center, style: testo.titleLarge),
          const SizedBox(height: 8),
          Text(
            messaggio,
            textAlign: TextAlign.center,
            style: testo.bodyLarge?.copyWith(
              color: context.colori.testoSecondario,
            ),
          ),
        ],
      ),
    );
  }
}

/// Riepilogo del giorno (RF_GD_4): pasti segnati su previsti, stato di ogni
/// pasto e obiettivo del piano.
class _Riepilogo extends StatelessWidget {
  const _Riepilogo({
    required this.giorno,
    required this.registrati,
    required this.obiettivi,
    required this.ieri,
  });

  final GiornoPiano giorno;
  final Map<String, CheckIn> registrati;
  final Obiettivi? obiettivi;
  final bool ieri;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final previsti = giorno.pasti.length;
    final fatti = giorno.pasti
        .where((p) => registrati.containsKey(p.chiave))
        .length;
    final kcalPiano = macroGiorno(giorno).kcal;
    final o = obiettivi;
    final quota = previsti == 0 ? 0.0 : fatti / previsti;
    final sullEroe = c.sullEroe;
    final secondario = sullEroe.withValues(alpha: 0.82);
    return SchedaEroe(
      key: const Key('riepilogo-oggi'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // L'anello ripete il numero del titolo: decorativo.
              ExcludeSemantics(
                child: AnelloProgresso(
                  valore: quota,
                  dimensione: 84,
                  spessore: 9,
                  colore: sullEroe,
                  traccia: sullEroe.withValues(alpha: 0.2),
                  child: Text(
                    '$fatti/$previsti',
                    style: testo.titleLarge?.copyWith(color: sullEroe),
                  ),
                ),
              ),
              const SizedBox(width: Spazi.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$fatti di $previsti pasti segnati${ieri ? ' ieri' : ''}',
                      style: testo.titleMedium?.copyWith(color: sullEroe),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      fatti == previsti
                          ? 'Giornata completa, ottimo lavoro.'
                          : 'Segna ogni pasto con un tocco.',
                      style: testo.bodyMedium?.copyWith(color: secondario),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Spazi.l),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in giorno.pasti)
                _PastoMini(tipo: p.tipo, stato: registrati[p.chiave]?.stato),
            ],
          ),
          const SizedBox(height: Spazi.l),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: sullEroe.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(Raggi.m),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.local_fire_department_outlined,
                  size: 20,
                  color: sullEroe,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Piano del giorno: ${kcalPiano.round()} kcal'
                        '${o == null ? '' : ' · obiettivo ${o.kcal} kcal'}',
                        style: testo.labelLarge?.copyWith(color: sullEroe),
                      ),
                      if (o != null)
                        Text(
                          'Proteine ${formattaValore(o.proteineG)} g · carboidrati '
                          '${formattaValore(o.carboidratiG)} g · grassi '
                          '${formattaValore(o.grassiG)} g',
                          style: testo.bodySmall?.copyWith(color: secondario),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pillola di un pasto nel riepilogo: icona dello stato (o cerchio vuoto)
/// e nome del pasto, chiara sopra la sfumatura verde.
class _PastoMini extends StatelessWidget {
  const _PastoMini({required this.tipo, required this.stato});

  final TipoPasto tipo;
  final StatoCheckIn? stato;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final s = stato;
    final fatto = s != null;
    final coloreIcona = s == null ? c.sullEroe : s.colore(context);
    return AnimatedContainer(
      duration: Durate.media,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: fatto ? c.sullEroe : c.sullEroe.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            s?.icona ?? Icons.radio_button_unchecked,
            size: 16,
            color: coloreIcona,
          ),
          const SizedBox(width: 6),
          Text(
            tipo.etichetta,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: fatto ? c.eroeFine : c.sullEroe),
          ),
        ],
      ),
    );
  }
}

/// Card di un pasto previsto con i quattro stati (pulsanti grandi, almeno
/// 48 dp) e, se l'invio non è riuscito, l'avviso con "Riprova".
class _PastoCheckIn extends StatelessWidget {
  const _PastoCheckIn({
    super.key,
    required this.pasto,
    required this.registrato,
    required this.inSospeso,
    required this.errore,
    required this.inCorso,
    required this.modificabile,
    required this.onScegli,
    required this.onRiprova,
  });

  final PastoPiano pasto;
  final CheckIn? registrato;
  final CheckIn? inSospeso;
  final String? errore;
  final bool inCorso;
  final bool modificabile;
  final ValueChanged<StatoCheckIn> onScegli;
  final VoidCallback? onRiprova;

  bool get _haAlternative =>
      pasto.voci.any((v) => v.alternative.any((a) => a.id != null));

  /// Descrizione del check-in registrato (alternativa scelta, nota).
  String? _dettaglio() {
    final r = registrato;
    if (r == null) return null;
    switch (r.stato) {
      case StatoCheckIn.alternativa:
        for (final v in pasto.voci) {
          for (final a in v.alternative) {
            if (a.id == r.alternativaId) {
              return 'Hai scelto ${a.alimento.nome} '
                  '(${formattaValore(a.quantitaG)} g) al posto di '
                  '${v.alimento.nome}';
            }
          }
        }
        return null;
      case StatoCheckIn.fuoriPiano:
        return [?r.etichetta, ?r.nota].join(' · ');
      case StatoCheckIn.saltato:
        return r.nota;
      case StatoCheckIn.seguito:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final r = registrato;
    final dettaglio = _dettaglio();
    final alimenti = pasto.voci
        .map((v) => '${v.alimento.nome} ${formattaValore(v.quantitaG)} g')
        .join(' · ');
    final segnato = r != null;
    return AnimatedContainer(
      duration: Durate.media,
      decoration: BoxDecoration(
        color: c.superficie,
        borderRadius: BorderRadius.circular(Raggi.l),
        border: Border.all(
          color: segnato
              ? r.stato.colore(context).withValues(alpha: 0.45)
              : c.bordo,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Spazi.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconaTonale(
                  icona: pasto.tipo.icona,
                  dimensione: 44,
                  colore: segnato ? r.stato.colore(context) : null,
                  sfondo: segnato
                      ? r.stato.colore(context).withValues(alpha: 0.13)
                      : null,
                ),
                const SizedBox(width: Spazi.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pasto.tipo.etichetta, style: testo.titleMedium),
                      Text(
                        [
                          if (pasto.orario != null) 'alle ${pasto.orario}',
                          '${macroPasto(pasto).kcal.round()} kcal',
                        ].join(' · '),
                        style: testo.bodyMedium?.copyWith(
                          color: c.testoSecondario,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: Durate.media,
                  transitionBuilder: (figlio, a) =>
                      ScaleTransition(scale: a, child: figlio),
                  child: r == null
                      ? const SizedBox.shrink()
                      : PillolaStato(key: ValueKey(r.stato), stato: r.stato),
                ),
              ],
            ),
            const SizedBox(height: Spazi.m),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.superficieAlta,
                borderRadius: BorderRadius.circular(Raggi.m),
              ),
              child: Text(alimenti, style: testo.bodyMedium),
            ),
            if (dettaglio != null && dettaglio.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                dettaglio,
                style: testo.bodySmall?.copyWith(color: c.testoSecondario),
              ),
            ],
            const SizedBox(height: Spazi.m),
            if (inCorso)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Salvataggio in corso',
                ),
              ),
            LayoutBuilder(
              builder: (context, vincoli) {
                // Due colonne: pulsanti grandi e allineati. Con testo molto
                // ingrandito si passa a una colonna sola.
                final duePerRiga =
                    MediaQuery.textScalerOf(context).scale(10) / 10 <= 1.3;
                final larghezza = duePerRiga
                    ? (vincoli.maxWidth - 8) / 2
                    : vincoli.maxWidth;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in StatoCheckIn.values)
                      SizedBox(
                        width: larghezza,
                        child: _PulsanteStato(
                          stato: s,
                          selezionato: r?.stato == s,
                          // Niente alternativa se il piano non ne prevede.
                          abilitato:
                              modificabile &&
                              !inCorso &&
                              (s != StatoCheckIn.alternativa || _haAlternative),
                          onTap: () => onScegli(s),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (!_haAlternative)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Per questo pasto il piano non prevede alternative.',
                  style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                ),
              ),
            if (errore != null) ...[
              const SizedBox(height: 12),
              MessaggioErrore(
                messaggio: inSospeso == null
                    ? errore!
                    : '$errore Hai scelto «${inSospeso!.stato.etichetta}».',
                onRiprova: inCorso ? null : onRiprova,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Uno dei quattro stati: pulsante grande con icona e nome.
class _PulsanteStato extends StatelessWidget {
  const _PulsanteStato({
    required this.stato,
    required this.selezionato,
    required this.abilitato,
    required this.onTap,
  });

  final StatoCheckIn stato;
  final bool selezionato;
  final bool abilitato;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final colore = stato.colore(context);
    final testo = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      selected: selezionato,
      child: ChoiceChip(
        key: Key('stato-${stato.valoreDb}'),
        avatar: Icon(
          stato.icona,
          color: selezionato ? c.superficie : colore,
          size: 20,
        ),
        label: SizedBox(
          width: double.infinity,
          child: Text(
            stato.etichetta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        labelStyle: testo?.copyWith(
          color: selezionato ? c.superficie : c.testo,
          fontWeight: FontWeight.w700,
        ),
        selected: selezionato,
        showCheckmark: false,
        backgroundColor: c.superficie,
        selectedColor: colore,
        side: BorderSide(color: selezionato ? colore : c.bordo),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Raggi.m),
        ),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        onSelected: abilitato
            ? (_) {
                Aptico.selezione();
                onTap();
              }
            : null,
      ),
    );
  }
}

/// Pasti extra del giorno e pulsante "+ Pasto extra" (RF_GD_6). Sono
/// mostrati a parte, senza stato né punti: non cambiano l'aderenza.
class _PastiExtra extends StatelessWidget {
  const _PastiExtra({
    required this.extra,
    required this.abilitato,
    required this.onAggiungi,
  });

  final List<PastoExtra> extra;
  final bool abilitato;
  final VoidCallback onAggiungi;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return Column(
      key: const Key('pasti-extra'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (extra.isNotEmpty) ...[
          Text('Pasti extra', style: testo.titleMedium),
          const SizedBox(height: 4),
          for (final e in extra)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.add_circle_outline, color: c.testoSecondario),
                  const SizedBox(width: 8),
                  Expanded(child: Text(e.descrizione, style: testo.bodyMedium)),
                ],
              ),
            ),
          Text(
            'Non contano nell\'aderenza.',
            style: testo.bodySmall?.copyWith(color: c.testoSecondario),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          key: const Key('aggiungi-pasto-extra'),
          onPressed: abilitato ? onAggiungi : null,
          icon: const Icon(Icons.add),
          label: const Text('Pasto extra'),
        ),
      ],
    );
  }
}
