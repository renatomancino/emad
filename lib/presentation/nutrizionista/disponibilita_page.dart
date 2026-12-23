import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/piano_alimentare.dart' show GiorniSettimana;
import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import '../../domain/regole/slot.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/componenti.dart';
import '../comuni/controlli.dart';
import '../comuni/formato_agenda.dart';
import '../comuni/stati_view.dart';

/// Disponibilità del nutrizionista (UC_GV_3, SC_GV_3, RF_GV_6): per ogni
/// giorno della settimana una o più fasce orarie e la durata della visita;
/// dalle fasce l'app ricava gli slot. Si apre dopo la registrazione (con
/// "Più tardi") e dal profilo. Modificare le fasce NON sposta le visite già
/// fissate. Gli orari sono sempre di Roma.
class DisponibilitaPage extends StatefulWidget {
  const DisponibilitaPage({super.key, required this.dip, this.adesso});

  final Dipendenze dip;

  /// Orologio, sostituibile nei test.
  final DateTime Function()? adesso;

  @override
  State<DisponibilitaPage> createState() => _DisponibilitaPageState();
}

class _DisponibilitaPageState extends State<DisponibilitaPage> {
  bool _caricamento = true;
  bool _salvataggio = false;
  String? _errore;
  String? _erroreSalvataggio;
  int _durata = DisponibilitaSettimanale.durataVisitaPredefinita;
  List<FasciaOraria> _fasce = [];

  DateTime get _adesso => (widget.adesso ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    setState(() {
      _caricamento = true;
      _errore = null;
    });
    try {
      final d = await widget.dip.agenda.disponibilita();
      if (!mounted) return;
      setState(() {
        _durata = d.durataMin;
        _fasce = List.of(d.fasce);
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

  List<FasciaOraria> _delGiorno(int giorno) =>
      _fasce.where((f) => f.giorno == giorno).toList()
        ..sort((a, b) => a.inizioMin.compareTo(b.inizioMin));

  void _aggiungi(int giorno) {
    final esistenti = _delGiorno(giorno);
    // Si propone una fascia dopo l'ultima, altrimenti 9:00-13:00.
    final inizio = esistenti.isEmpty
        ? 9 * 60
        : (esistenti.last.fineMin + 60).clamp(0, 22 * 60);
    final fine = (inizio + 4 * 60).clamp(0, 24 * 60);
    setState(() {
      _fasce = [
        ..._fasce,
        FasciaOraria(giorno: giorno, inizioMin: inizio, fineMin: fine),
      ];
      _erroreSalvataggio = null;
    });
  }

  /// Sostituisce (o toglie, con [nuova] nulla) la prima fascia uguale a [f]:
  /// due fasce identiche, già segnalate come sovrapposte, restano distinte.
  void _sostituisci(FasciaOraria f, FasciaOraria? nuova) {
    var fatto = false;
    setState(() {
      _fasce = [
        for (final x in _fasce)
          if (!fatto && x == f)
            ...() {
              fatto = true;
              return nuova == null ? <FasciaOraria>[] : [nuova];
            }()
          else
            x,
      ];
      _erroreSalvataggio = null;
    });
  }

  void _rimuovi(FasciaOraria f) => _sostituisci(f, null);

  Future<void> _scegliOra(FasciaOraria f, {required bool inizio}) async {
    final attuale = inizio ? f.inizioMin : f.fineMin;
    final scelta = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: attuale ~/ 60, minute: attuale % 60),
      helpText: inizio ? 'Ora di inizio' : 'Ora di fine',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (scelta == null || !mounted) return;
    final minuti = scelta.hour * 60 + scelta.minute;
    final nuova = inizio
        ? f.copiaCon(inizioMin: minuti)
        : f.copiaCon(fineMin: minuti);
    _sostituisci(f, nuova);
  }

  void _concludi() {
    final primo = widget.dip.auth.primoAccesso;
    // Solo al primo accesso: l'avviso fa ricaricare il router, che altrimenti
    // rimetterebbe questa pagina subito dopo il ritorno al calendario.
    if (primo) widget.dip.auth.concludiOnboarding();
    // Primo accesso: si prosegue con l'elenco pazienti (UC_GA_2, passo 6).
    // Altrimenti si torna da dove si era arrivati (profilo o calendario).
    if (!primo && context.canPop()) {
      context.pop();
    } else {
      context.go(primo ? Rotte.nutPazienti : Rotte.nutProfilo);
    }
  }

  Future<void> _salva() async {
    setState(() {
      _salvataggio = true;
      _erroreSalvataggio = null;
    });
    try {
      await widget.dip.agenda.salvaDisponibilita(
        DisponibilitaSettimanale(durataMin: _durata, fasce: _fasce),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Disponibilità salvata.')));
      _concludi();
    } on ErroreOperazione catch (e) {
      // Si resta qui con tutto ciò che è stato inserito.
      if (!mounted) return;
      setState(() {
        _salvataggio = false;
        _erroreSalvataggio = e.messaggio;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final primo = widget.dip.auth.primoAccesso;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Disponibilità'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(child: _corpo(primo)),
    );
  }

  Widget _corpo(bool primo) {
    if (_caricamento) return const CaricamentoView();
    if (_errore != null) {
      return ErroreView(messaggio: _errore!, onRiprova: _carica);
    }
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final errore = validaFasce(_fasce);
    final disponibilita = DisponibilitaSettimanale(
      durataMin: _durata,
      fasce: _fasce,
    );
    final lista = ListView(
      padding: const EdgeInsets.all(Spazi.pagina),
      children: [
        Text('Quando ricevi?', style: testo.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'Indica i giorni e le fasce orarie in cui ricevi e la durata della '
          'visita: i pazienti potranno prenotare gli orari liberi che ne '
          'derivano. Gli orari sono quelli italiani.',
          style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
        ),
        const SizedBox(height: 16),
        SchedaSezione(
          titolo: 'Durata della visita',
          child: SelettorePillole<int>(
            opzioni: [
              for (final m in {
                ...durateVisitaProposte,
                _durata,
              }.toList()..sort())
                OpzioneSelettore(m, '$m min'),
            ],
            selezionato: _durata,
            onCambiato: (m) => setState(() {
              _durata = m;
              _erroreSalvataggio = null;
            }),
          ),
        ),
        const SizedBox(height: 12),
        for (final giorno in GiorniSettimana.tutti) ...[
          _SchedaGiorno(
            giorno: giorno,
            fasce: _delGiorno(giorno),
            durata: _durata,
            onAggiungi: () => _aggiungi(giorno),
            onRimuovi: _rimuovi,
            onScegliOra: _scegliOra,
          ),
          const SizedBox(height: 8),
        ],
        if (errore != null) ...[
          const SizedBox(height: 4),
          Text(
            errore,
            key: const Key('errore-fasce'),
            style: testo.bodyMedium?.copyWith(color: c.errore),
          ),
        ],
        const SizedBox(height: 8),
        _Anteprima(disponibilita: disponibilita, adesso: _adesso),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 20, color: c.testoSecondario),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Modificare gli orari non sposta le visite già fissate: '
                'restano dove sono.',
                key: const Key('avviso-visite-fissate'),
                style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
              ),
            ),
          ],
        ),
      ],
    );
    // Salva e "Più tardi" restano sempre raggiungibili in fondo allo schermo.
    return Column(
      children: [
        Expanded(child: lista),
        Container(
          padding: const EdgeInsets.fromLTRB(Spazi.pagina, 8, Spazi.pagina, 8),
          decoration: BoxDecoration(
            color: c.superficie,
            border: Border(top: BorderSide(color: c.bordo)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_erroreSalvataggio != null) ...[
                MessaggioErrore(
                  messaggio: _erroreSalvataggio!,
                  onRiprova: _salvataggio ? null : _salva,
                ),
                const SizedBox(height: 8),
              ],
              PulsantePrimario(
                key: const Key('salva-disponibilita'),
                etichetta: 'Salva disponibilità',
                inCorso: _salvataggio,
                onPressed: errore == null ? _salva : null,
              ),
              TextButton(
                key: const Key('piu-tardi'),
                onPressed: _salvataggio ? null : _concludi,
                child: Text(primo ? 'Più tardi' : 'Indietro'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Un giorno della settimana con le sue fasce.
class _SchedaGiorno extends StatelessWidget {
  const _SchedaGiorno({
    required this.giorno,
    required this.fasce,
    required this.durata,
    required this.onAggiungi,
    required this.onRimuovi,
    required this.onScegliOra,
  });

  final int giorno;
  final List<FasciaOraria> fasce;
  final int durata;
  final VoidCallback onAggiungi;
  final ValueChanged<FasciaOraria> onRimuovi;
  final Future<void> Function(FasciaOraria, {required bool inizio}) onScegliOra;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return SchedaSezione(
      titolo: GiorniSettimana.nome(giorno),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fasce.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Non ricevi',
                style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
              ),
            ),
          for (var i = 0; i < fasce.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton(
                        key: Key('fascia-$giorno-$i-inizio'),
                        onPressed: () => onScegliOra(fasce[i], inizio: true),
                        child: Text(fasce[i].inizioTesto),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text('–'),
                      ),
                      OutlinedButton(
                        key: Key('fascia-$giorno-$i-fine'),
                        onPressed: () => onScegliOra(fasce[i], inizio: false),
                        child: Text(fasce[i].fineTesto),
                      ),
                      IconButton(
                        key: Key('fascia-$giorno-$i-elimina'),
                        tooltip: 'Rimuovi fascia',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => onRimuovi(fasce[i]),
                      ),
                    ],
                  ),
                  Text(
                    slotInFascia(fasce[i], durata) == 0
                        ? 'Troppo corta per una visita'
                        : '${slotInFascia(fasce[i], durata)} slot',
                    style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                  ),
                ],
              ),
            ),
          TextButton.icon(
            key: Key('aggiungi-fascia-$giorno'),
            onPressed: onAggiungi,
            icon: const Icon(Icons.add),
            label: const Text('Aggiungi fascia'),
          ),
        ],
      ),
    );
  }
}

/// Anteprima degli slot che ne derivano nei prossimi giorni (SC_GV_3, passo 4).
class _Anteprima extends StatelessWidget {
  const _Anteprima({required this.disponibilita, required this.adesso});

  final DisponibilitaSettimanale disponibilita;
  final DateTime adesso;

  static const _giorni = 14;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final oggi = dataRoma(adesso);
    final slot = generaSlot(
      disponibilita: disponibilita,
      occupati: const [],
      da: oggi,
      a: DateTime(oggi.year, oggi.month, oggi.day + _giorni - 1),
      adesso: adesso,
    );
    final perGiorno = raggruppaPerGiorno(slot);
    return SchedaSezione(
      key: const Key('anteprima-slot'),
      titolo: 'Slot dei prossimi $_giorni giorni',
      child: perGiorno.isEmpty
          ? Text(
              'Nessuno slot: aggiungi almeno una fascia abbastanza lunga per '
              'una visita.',
              style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${slot.length} orari prenotabili',
                  style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
                ),
                const SizedBox(height: 8),
                for (final e in perGiorno.entries.take(6)) ...[
                  Text(FormatoAgenda.data(e.key), style: testo.labelLarge),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in e.value)
                        Chip(
                          label: Text(FormatoAgenda.ora(s.inizio)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                if (perGiorno.length > 6)
                  Text(
                    'e altri giorni…',
                    style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                  ),
              ],
            ),
    );
  }
}
