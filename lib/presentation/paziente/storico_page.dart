import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/componenti.dart';
import '../comuni/controlli.dart';
import '../comuni/formato_data.dart';
import '../comuni/stati_view.dart';
import '../nutrizionista/alimenti/ricerca_alimento.dart' show formattaValore;
import 'check_in_stile.dart';

/// Testi dello storico (in un punto solo, così i test li ritrovano).
abstract final class TestiStorico {
  static const titolo = 'Storico dei check-in';
  static const vuotoTitolo = 'Non ci sono ancora check-in';
  static const vuotoMessaggio =
      'Inizia dai pasti di oggi: segnali nella sezione Oggi e qui troverai '
      'come sono andati i giorni passati.';
  static const vuotoNutrizionista =
      'Il paziente non ha ancora segnato nessun pasto. Se non l\'hai già '
      'fatto, imposta gli obiettivi e il piano.';

  /// Paziente archiviato: niente inviti a piano e obiettivi.
  static const vuotoArchiviato =
      'Il paziente non ha segnato nessun pasto prima dell\'archiviazione.';
  static const fine = 'Inizio dello storico';
  static const caricamentoFallito =
      'Non sono riuscito a caricare altri giorni.';
  static const aggiornamentoFallito =
      'Aggiornamento non riuscito: vedi gli ultimi dati scaricati.';
}

/// Storico dei check-in del paziente (UC_GD_3, RF_GD_8), dentro Andamento.
///
/// Elenco per giorno, dal più recente: aderenza del giorno, pasti con lo
/// stato (stessi colori della sezione Oggi), alternativa, etichetta e nota
/// del fuori piano, commenti del nutrizionista in evidenza, pasti extra a
/// parte e senza punteggio. Si carica a pagine di 14 giorni scorrendo verso
/// il basso. **Sola lettura**: la correzione resta nella sezione Oggi.
///
/// Con [pazienteId] è la sezione Check-in del **dettaglio paziente** del
/// nutrizionista (UC_GAD_2, RF_GAD_3): stessa lista, incorporata in una
/// scheda ([incorporata]); il tocco su un check-in chiama [onVoce] (commento,
/// UC_GC_1).
class StoricoPage extends StatefulWidget {
  const StoricoPage({
    super.key,
    required this.dip,
    this.adesso = DateTime.now,
    this.pazienteId,
    this.incorporata = false,
    this.onVoce,
    this.solaLettura = false,
  });

  final Dipendenze dip;
  final DateTime Function() adesso;

  /// `null` = il paziente collegato.
  final String? pazienteId;

  /// Senza Scaffold né barra: dentro il dettaglio paziente.
  final bool incorporata;

  /// Tocco su un check-in (solo per il nutrizionista).
  final void Function(VoceStorico voce)? onVoce;

  /// Paziente archiviato (dettaglio del nutrizionista): stato vuoto senza
  /// inviti a modificare piano e obiettivi.
  final bool solaLettura;

  bool get perNutrizionista => pazienteId != null;

  @override
  State<StoricoPage> createState() => _StoricoPageState();
}

class _StoricoPageState extends State<StoricoPage> {
  final _scorrimento = ScrollController();
  String? _pazienteId;
  final List<GiornoStorico> _giorni = [];

  /// Fine (compresa) della prossima pagina da chiedere; `null` = finite.
  DateTime? _prossima;
  bool _inCaricamento = false;
  bool _primaCaricata = false;
  Object? _errore;

  /// Generazione dell'elenco: il "tira per aggiornare" ricomincia da capo e
  /// le risposte delle richieste precedenti si scartano.
  int _generazione = 0;

  @override
  void initState() {
    super.initState();
    _pazienteId = widget.pazienteId;
    _scorrimento.addListener(_seServeCaricaAltro);
    _ricomincia();
  }

  @override
  void dispose() {
    _scorrimento.dispose();
    super.dispose();
  }

  /// Vicino al fondo dell'elenco si chiede la pagina successiva.
  void _seServeCaricaAltro() {
    if (!_scorrimento.hasClients) return;
    final p = _scorrimento.position;
    if (p.pixels > p.maxScrollExtent - 600) _caricaAltro();
  }

  /// Elenco mostrato prima del "tira per aggiornare": se l'aggiornamento
  /// fallisce si rimette quello invece di svuotare la pagina.
  List<GiornoStorico>? _precedenti;
  DateTime? _prossimaPrecedente;

  Future<void> _ricomincia() async {
    _generazione++;
    _precedenti = _primaCaricata && _giorni.isNotEmpty ? [..._giorni] : null;
    _prossimaPrecedente = _prossima;
    setState(() {
      _giorni.clear();
      _prossima = soloData(widget.adesso());
      _primaCaricata = false;
      _errore = null;
      _inCaricamento = false;
    });
    await _caricaAltro();
  }

  /// Carica la prossima pagina. Una pagina di 14 giorni senza dati non si
  /// mostra: si passa subito alla successiva, finché ce ne sono.
  Future<void> _caricaAltro() async {
    final al = _prossima;
    if (_inCaricamento || al == null || (_errore != null && _primaCaricata)) {
      return;
    }
    final generazione = _generazione;
    setState(() => _inCaricamento = true);
    try {
      final id = _pazienteId ?? await widget.dip.collegamento.mioPazienteId();
      var pagina = id == null
          ? null
          : await widget.dip.checkIn.storico(id, al: al);
      while (pagina != null && pagina.giorni.isEmpty && pagina.altri) {
        pagina = await widget.dip.checkIn.storico(
          id!,
          al: pagina.dal.subtract(const Duration(days: 1)),
        );
      }
      if (!mounted || generazione != _generazione) return;
      setState(() {
        _pazienteId = id;
        _giorni.addAll(pagina?.giorni ?? const []);
        _prossima = pagina != null && pagina.altri
            ? pagina.dal.subtract(const Duration(days: 1))
            : null;
        _primaCaricata = true;
        _errore = null;
        _inCaricamento = false;
      });
      // Se la pagina non riempie lo schermo non si può scorrere: si chiede
      // subito la successiva.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _scorrimento.hasClients &&
            _scorrimento.position.maxScrollExtent < 600) {
          _caricaAltro();
        }
      });
    } catch (e) {
      if (!mounted || generazione != _generazione) return;
      final precedenti = _precedenti;
      if (precedenti != null && _giorni.isEmpty) {
        // Aggiornamento fallito con dati già a schermo: restano quelli.
        setState(() {
          _giorni.addAll(precedenti);
          _prossima = _prossimaPrecedente;
          _primaCaricata = true;
          _inCaricamento = false;
          _errore = null;
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(TestiStorico.aggiornamentoFallito)),
          );
        return;
      }
      setState(() {
        _errore = e;
        _inCaricamento = false;
      });
    } finally {
      // Dopo il primo esito l'elenco salvato non serve più.
      if (generazione == _generazione) _precedenti = null;
    }
  }

  /// "Riprova" dopo un errore a metà elenco: si riparte dalla pagina fallita.
  void _riprova() {
    setState(() => _errore = null);
    _caricaAltro();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.incorporata) return _corpo();
    return Scaffold(
      appBar: AppBar(title: const Text(TestiStorico.titolo)),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    if (!_primaCaricata) {
      final errore = _errore;
      if (errore == null) return const CaricamentoView();
      return ErroreView(
        messaggio: errore is ErroreOperazione
            ? errore.messaggio
            : Testi.erroreRete,
        onRiprova: _ricomincia,
      );
    }
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return RefreshIndicator(
      onRefresh: _ricomincia,
      child: _giorni.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 48),
                // Center: dentro un ListView l'icona si allargherebbe a tutta riga.
                const Center(
                  child: IconaTonale(icona: Icons.history, dimensione: 80),
                ),
                const SizedBox(height: 20),
                Text(
                  TestiStorico.vuotoTitolo,
                  key: const Key('storico-vuoto'),
                  textAlign: TextAlign.center,
                  style: testo.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  widget.solaLettura
                      ? TestiStorico.vuotoArchiviato
                      : widget.perNutrizionista
                      ? TestiStorico.vuotoNutrizionista
                      : TestiStorico.vuotoMessaggio,
                  textAlign: TextAlign.center,
                  style: testo.bodyLarge?.copyWith(color: c.testoSecondario),
                ),
              ],
            )
          : ListView.builder(
              key: const Key('storico-elenco'),
              controller: _scorrimento,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              // Un elemento in più in fondo: caricamento, errore o fine.
              itemCount: _giorni.length + 1,
              itemBuilder: (context, i) {
                if (i < _giorni.length) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _CardGiorno(
                      giorno: _giorni[i],
                      anno: _giorni[i].data.year != widget.adesso().year,
                      perNutrizionista: widget.perNutrizionista,
                      onVoce: widget.onVoce,
                    ),
                  );
                }
                if (_errore != null) {
                  return MessaggioErrore(
                    messaggio: TestiStorico.caricamentoFallito,
                    onRiprova: _riprova,
                  );
                }
                if (_prossima != null) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    TestiStorico.fine,
                    key: const Key('storico-fine'),
                    textAlign: TextAlign.center,
                    style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
                  ),
                );
              },
            ),
    );
  }
}

/// Un giorno dello storico.
class _CardGiorno extends StatelessWidget {
  const _CardGiorno({
    required this.giorno,
    required this.anno,
    this.perNutrizionista = false,
    this.onVoce,
  });

  final GiornoStorico giorno;
  final bool perNutrizionista;
  final void Function(VoceStorico voce)? onVoce;

  /// Mostra l'anno (giorni di un anno diverso da quello in corso).
  final bool anno;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final aderenza = giorno.aderenza;
    final segnati = giorno.voci.length;
    final previsti = giorno.pastiPrevisti.length;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${FormatoData.lunga(giorno.data)}'
                    '${anno ? ' ${giorno.data.year}' : ''}',
                    style: testo.titleMedium,
                  ),
                ),
                if (aderenza != null)
                  Text(
                    'Aderenza ${(aderenza * 100).round()}%',
                    style: testo.labelLarge?.copyWith(color: c.primario),
                  ),
              ],
            ),
            if (previsti > 0)
              Text(
                '$segnati di $previsti pasti segnati',
                style: testo.bodySmall?.copyWith(color: c.testoSecondario),
              ),
            for (final v in giorno.voci)
              _RigaVoce(
                voce: v,
                perNutrizionista: perNutrizionista,
                onTap: onVoce == null ? null : () => onVoce!(v),
              ),
            if (giorno.extra.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final e in giorno.extra)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.add_circle_outline,
                        size: 20,
                        color: c.testoSecondario,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pasto extra: ${e.descrizione}',
                          style: testo.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                'I pasti extra non contano nell\'aderenza.',
                style: testo.bodySmall?.copyWith(color: c.testoSecondario),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Un check-in: pasto, stato, dettagli e commenti del nutrizionista.
class _RigaVoce extends StatelessWidget {
  const _RigaVoce({
    required this.voce,
    this.perNutrizionista = false,
    this.onTap,
  });

  final VoceStorico voce;
  final bool perNutrizionista;
  final VoidCallback? onTap;

  String? get _dettaglio {
    final c = voce.checkIn;
    return switch (c.stato) {
      StatoCheckIn.alternativa when voce.alternativaNome != null =>
        '${voce.alternativaNome}'
            '${voce.alternativaQuantitaG == null ? '' : ' ${formattaValore(voce.alternativaQuantitaG!)} g'}',
      StatoCheckIn.fuoriPiano => [?c.etichetta, ?c.nota].join(' · '),
      StatoCheckIn.saltato => c.nota,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final dettaglio = _dettaglio;
    final riga = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    voce.tipo.etichetta,
                    if (voce.orario != null) voce.orario!,
                  ].join(' · '),
                  style: testo.bodyLarge,
                ),
              ),
              PillolaStato(stato: voce.checkIn.stato),
            ],
          ),
          if (dettaglio != null && dettaglio.isNotEmpty)
            Text(
              dettaglio,
              style: testo.bodySmall?.copyWith(color: c.testoSecondario),
            ),
          for (final m in voce.commenti)
            Container(
              key: const Key('commento-storico'),
              width: double.infinity,
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.primarioTonale,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.chat_bubble_outline, size: 18, color: c.primario),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: perNutrizionista
                                ? 'Tu, ${FormatoData.compatta(m.creatoIl)}: '
                                : 'Il tuo nutrizionista: ',
                            style: testo.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(text: m.testo, style: testo.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return riga;
    return InkWell(
      key: Key('voce-${voce.checkIn.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: riga,
    );
  }
}
