import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/regole/aderenza.dart';
import '../../domain/regole/aderenza_per_pasto.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../../domain/regole/soglie.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/componenti.dart';
import '../comuni/semaforo_view.dart';
import '../comuni/stati_view.dart';
import '../paziente/check_in_stile.dart';

/// Periodo dell'aderenza per pasto (scheda: 2 / 4 / 8 settimane).
enum PeriodoPerPasto {
  dueSettimane('2 settimane', 2),
  quattroSettimane('4 settimane', 4),
  ottoSettimane('8 settimane', 8);

  const PeriodoPerPasto(this.etichetta, this.settimane);

  final String etichetta;
  final int settimane;
}

/// Testi dell'aderenza per pasto.
abstract final class TestiPerPasto {
  static const insufficienti = 'Dati insufficienti';
  static String get spiegazioneSoglia =>
      'Una percentuale compare con almeno $minimoCheckInPerCella check-in '
      'nella casella; "–" vuol dire dati insufficienti. Contano solo i pasti '
      'segnati; i pasti extra non entrano.';
}

/// Sezione "Aderenza per pasto" del dettaglio paziente (UC_GM_3, SC_GM_3,
/// RF_GM_5): griglia tipo di pasto × giorno della settimana con percentuali,
/// punti deboli, dettaglio dei conteggi al tocco e accesso al piano.
///
/// Una sola lettura (i check-in del periodo, già con il tipo di pasto) e
/// calcolo in `aderenza_per_pasto.dart`: non serve una funzione SQL.
class AderenzaPerPastoView extends StatefulWidget {
  const AderenzaPerPastoView({
    super.key,
    required this.dip,
    required this.pazienteId,
    required this.onApriPiano,
    this.adesso = DateTime.now,
  });

  final Dipendenze dip;
  final String pazienteId;

  /// `null` = paziente archiviato (piano in sola lettura).
  final VoidCallback? onApriPiano;
  final DateTime Function() adesso;

  @override
  State<AderenzaPerPastoView> createState() => _AderenzaPerPastoViewState();
}

class _AderenzaPerPastoViewState extends State<AderenzaPerPastoView> {
  PeriodoPerPasto _periodo = PeriodoPerPasto.quattroSettimane;
  AderenzaPerPasto? _dati;
  Object? _errore;
  int _richiesta = 0;

  @override
  void initState() {
    super.initState();
    widget.dip.checkIn.addListener(_carica);
    _carica();
  }

  @override
  void dispose() {
    widget.dip.checkIn.removeListener(_carica);
    super.dispose();
  }

  Future<void> _carica() async {
    final numero = ++_richiesta;
    setState(() {
      _errore = null;
      _dati = null;
    });
    final oggi = soloData(widget.adesso());
    final dal = oggi.subtract(Duration(days: _periodo.settimane * 7 - 1));
    try {
      final giorni = await widget.dip.checkIn.giorni(
        widget.pazienteId,
        dal: dal,
        al: oggi,
      );
      if (!mounted || numero != _richiesta) return;
      setState(() => _dati = aderenzaPerPasto(giorni, dal: dal, al: oggi));
    } on ErroreOperazione catch (e) {
      if (!mounted || numero != _richiesta) return;
      setState(() => _errore = e);
    }
  }

  void _dettaglio(CellaAderenza c) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => _DettaglioCella(
        cella: c,
        onApriPiano: widget.onApriPiano == null
            ? null
            : () {
                Navigator.pop(context);
                widget.onApriPiano!();
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final dati = _dati;
    final Widget contenuto;
    if (dati == null) {
      final e = _errore;
      contenuto = e == null
          ? const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          : ErroreView(
              messaggio: e is ErroreOperazione ? e.messaggio : Testi.erroreRete,
              onRiprova: _carica,
            );
    } else if (dati.vuoto) {
      contenuto = const StatoVuotoView(
        icona: Icons.grid_view,
        titolo: 'Nessun check-in nel periodo',
        messaggio:
            'Quando il paziente segna i pasti, qui vedrai quali segue di '
            'più e quali salta.',
      );
    } else {
      final deboli = dati.puntiDeboli();
      contenuto = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dati.insufficiente)
            Text(
              '${TestiPerPasto.insufficienti}: servono almeno '
              '$minimoCheckInPerCella check-in per pasto e giorno. Prova un '
              'periodo più lungo.',
              key: const Key('per-pasto-insufficienti'),
              style: testo.bodyMedium,
            )
          else if (deboli.isEmpty)
            Text(
              'Nessun punto debole: tutti i pasti sono sopra il '
              '${TestiSemaforo.percentuale(sogliaVerde)}.',
              style: testo.bodyMedium,
            )
          else ...[
            Text('Punti deboli', style: testo.titleSmall),
            const SizedBox(height: 4),
            for (final d in deboli)
              Text(
                '${d.nome}: ${TestiSemaforo.percentuale(d.media!)}',
                key: const Key('punto-debole'),
                style: testo.bodyMedium,
              ),
          ],
          const SizedBox(height: 12),
          // La griglia scorre di lato da sola: i nomi dei pasti restano fissi.
          _Griglia(dati: dati, onCella: _dettaglio),
          const SizedBox(height: 8),
          Text(
            TestiPerPasto.spiegazioneSoglia,
            style: testo.bodySmall?.copyWith(color: c.testoSecondario),
          ),
          if (widget.onApriPiano != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Apri nel piano'),
              onPressed: widget.onApriPiano,
            ),
          ],
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _carica,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SelettorePillole<PeriodoPerPasto>(
            opzioni: [
              for (final p in PeriodoPerPasto.values)
                OpzioneSelettore(p, p.etichetta),
            ],
            selezionato: _periodo,
            onCambiato: (p) {
              setState(() => _periodo = p);
              _carica();
            },
          ),
          const SizedBox(height: 12),
          contenuto,
        ],
      ),
    );
  }
}

/// Tabella tipo di pasto × giorno, con la colonna dei totali.
///
/// A 360 dp i 7 giorni più "Tutti" non entrano con caselle da 48 dp (area di
/// tocco minima): la colonna dei nomi dei pasti resta **fissa** a sinistra e
/// solo i giorni scorrono di lato, così scorrendo fino a Domenica e Tutti si
/// sa sempre di quale pasto è ogni riga. Le righe hanno un'altezza fissa
/// (che cresce con il testo di sistema) perché le due parti restino allineate.
class _Griglia extends StatelessWidget {
  const _Griglia({required this.dati, required this.onCella});

  final AderenzaPerPasto dati;
  final void Function(CellaAderenza) onCella;

  @override
  Widget build(BuildContext context) {
    final stile = Theme.of(context).textTheme.labelMedium;
    final scala = MediaQuery.textScalerOf(context);
    // Altezza di riga: la casella (40) più il margine, o di più col testo
    // ingrandito.
    final altezzaRiga = scala.scale(20) + 24 < 44 ? 44.0 : scala.scale(20) + 24;
    final altezzaIntestazione = scala.scale(16) + 12;
    Widget intestazione(String t) => SizedBox(
      height: altezzaIntestazione,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(t, style: stile, textAlign: TextAlign.center),
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Colonna fissa con i nomi dei pasti.
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: altezzaIntestazione),
            for (final t in dati.tipi)
              SizedBox(
                height: altezzaRiga,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(t.etichetta, style: stile),
                  ),
                ),
              ),
          ],
        ),
        // Giorni e totali, scorrevoli.
        Expanded(
          child: SingleChildScrollView(
            key: const Key('griglia-per-pasto'),
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  children: [
                    for (final g in GiorniSettimana.tutti)
                      intestazione(GiorniSettimana.abbreviato(g)),
                    intestazione('Tutti'),
                  ],
                ),
                for (final t in dati.tipi)
                  TableRow(
                    children: [
                      for (final g in GiorniSettimana.tutti)
                        SizedBox(
                          height: altezzaRiga,
                          child: _Cella(
                            cella: dati.cella(t, g),
                            onTap: onCella,
                          ),
                        ),
                      SizedBox(
                        height: altezzaRiga,
                        child: _Cella(cella: dati.totale(t), onTap: onCella),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Cella extends StatelessWidget {
  const _Cella({required this.cella, required this.onTap});

  final CellaAderenza cella;
  final void Function(CellaAderenza) onTap;

  @override
  Widget build(BuildContext context) {
    final p = cella.percentuale;
    // Colore dalle stesse soglie del semaforo; il numero resta sempre
    // scritto (il colore non è l'unica informazione).
    final colore = p == null
        ? context.colori.testoSecondario
        : semaforo(p).colore(context);
    final testo = p == null ? '–' : TestiSemaforo.percentuale(p);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: true,
        label:
            '${cella.nome}: ${p == null ? TestiPerPasto.insufficienti : testo}',
        excludeSemantics: true,
        child: InkWell(
          key: Key(
            'cella-${cella.tipo?.name}-${cella.giornoSettimana ?? 'tutti'}',
          ),
          borderRadius: BorderRadius.circular(8),
          onTap: cella.numero == 0 ? null : () => onTap(cella),
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: colore.withValues(alpha: p == null ? 0.06 : 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              testo,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: colore, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

/// Conteggi per stato di una cella, con il fuori piano distinto.
class _DettaglioCella extends StatelessWidget {
  const _DettaglioCella({required this.cella, required this.onApriPiano});

  final CellaAderenza cella;
  final VoidCallback? onApriPiano;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final p = cella.percentuale;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(cella.nome, style: testo.titleLarge),
            const SizedBox(height: 4),
            Text(
              p == null
                  ? '${TestiPerPasto.insufficienti} '
                        '(${cella.numero} check-in, ne servono '
                        '$minimoCheckInPerCella)'
                  : 'Aderenza ${TestiSemaforo.percentuale(p)} su '
                        '${cella.numero} check-in',
              style: testo.bodyMedium,
            ),
            const SizedBox(height: 12),
            for (final s in StatoCheckIn.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    PillolaStato(stato: s),
                    const Spacer(),
                    Text(
                      '${cella.conteggi[s]} '
                      '${cella.conteggi[s] == 1 ? 'volta' : 'volte'}',
                      key: Key('conteggio-${s.name}'),
                      style: testo.bodyLarge,
                    ),
                  ],
                ),
              ),
            if (onApriPiano != null) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Apri nel piano'),
                onPressed: onApriPiano,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
