import 'package:material_ui/material_ui.dart';

import '../../core/dipendenze.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/visita.dart';
import '../../domain/regole/visite.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/componenti.dart';
import '../comuni/controlli.dart';
import '../comuni/formato_agenda.dart';

/// Finestra di prenotazione di un paziente (UC_GV_4, RF_GV_7): il periodo in
/// cui può prenotare da solo la prossima visita. Si imposta dalla scheda del
/// paziente; di default si apre [giorniAperturaFinestraDopoUltimaVisita]
/// giorni dopo l'ultima visita e dura [giorniDurataFinestra] giorni.
class FinestraPrenotazioneCard extends StatefulWidget {
  const FinestraPrenotazioneCard({
    super.key,
    required this.dip,
    required this.pazienteId,
    required this.ultimaVisita,
    this.adesso = DateTime.now,
  });

  final Dipendenze dip;
  final String pazienteId;
  final DateTime? ultimaVisita;
  final DateTime Function() adesso;

  @override
  State<FinestraPrenotazioneCard> createState() =>
      _FinestraPrenotazioneCardState();
}

class _FinestraPrenotazioneCardState extends State<FinestraPrenotazioneCard> {
  FinestraPrenotazione? _finestra;
  bool _caricamento = true;
  String? _errore;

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
      final f = await widget.dip.agenda.finestra(widget.pazienteId);
      if (!mounted) return;
      setState(() {
        _finestra = f;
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

  Future<void> _modifica() async {
    final iniziale =
        _finestra ??
        finestraPredefinita(
          ultimaVisita: widget.ultimaVisita,
          oggi: widget.adesso(),
        );
    final scelta = await showModalBottomSheet<FinestraPrenotazione>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FinestraSheet(
        iniziale: iniziale,
        dip: widget.dip,
        pazienteId: widget.pazienteId,
        adesso: widget.adesso,
      ),
    );
    if (scelta == null || !mounted) return;
    setState(() => _finestra = scelta);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Finestra salvata.')));
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return SchedaSezione(
      key: const Key('finestra-prenotazione'),
      titolo: 'Finestra di prenotazione',
      child: _caricamento
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          : _errore != null
          ? MessaggioErrore(messaggio: _errore!, onRiprova: _carica)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _descrizione(),
                  key: const Key('finestra-testo'),
                  style: testo.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Dentro la finestra il paziente può prenotare da solo uno '
                  'slot libero.',
                  style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('modifica-finestra'),
                  onPressed: _modifica,
                  icon: const Icon(Icons.edit_calendar_outlined),
                  label: Text(
                    _finestra == null
                        ? 'Imposta finestra'
                        : 'Modifica finestra',
                  ),
                ),
              ],
            ),
    );
  }

  String _descrizione() {
    final f = _finestra;
    if (f == null) return 'Non impostata: il paziente non può prenotare.';
    final periodo =
        'dal ${FormatoAgenda.data(f.dal)} '
        'al ${FormatoAgenda.data(f.al)}';
    return switch (statoFinestra(f, widget.adesso())) {
      StatoFinestra.aperta => 'Aperta, $periodo.',
      StatoFinestra.nonAncoraAperta => 'Si aprirà $periodo.',
      StatoFinestra.chiusa => 'Chiusa (era $periodo).',
      StatoFinestra.nonImpostata => 'Non impostata.',
    };
  }
}

/// Scelta delle due date; salva e chiude, oppure mostra l'errore tenendo i
/// valori inseriti.
class _FinestraSheet extends StatefulWidget {
  const _FinestraSheet({
    required this.iniziale,
    required this.dip,
    required this.pazienteId,
    required this.adesso,
  });

  final FinestraPrenotazione iniziale;
  final Dipendenze dip;
  final String pazienteId;
  final DateTime Function() adesso;

  @override
  State<_FinestraSheet> createState() => _FinestraSheetState();
}

class _FinestraSheetState extends State<_FinestraSheet> {
  late DateTime _dal = widget.iniziale.dal;
  late DateTime _al = widget.iniziale.al;
  bool _inCorso = false;
  String? _errore;

  Future<void> _scegli({required bool dal}) async {
    final oggi = widget.adesso();
    final base = DateTime(oggi.year, oggi.month, oggi.day);
    final attuale = dal ? _dal : _al;
    final scelta = await showDatePicker(
      context: context,
      initialDate: attuale,
      firstDate: attuale.isBefore(base) ? attuale : base,
      lastDate: DateTime(base.year + 2, base.month, base.day),
      helpText: dal ? 'Da quando si può prenotare' : 'Fino a quando',
    );
    if (scelta == null) return;
    setState(() {
      final d = DateTime(scelta.year, scelta.month, scelta.day);
      if (dal) {
        _dal = d;
        if (_al.isBefore(_dal)) _al = _dal;
      } else {
        _al = d;
      }
      _errore = null;
    });
  }

  Future<void> _salva() async {
    final f = FinestraPrenotazione.date(_dal, _al);
    final problema = validaFinestra(f);
    if (problema != null) {
      setState(() => _errore = problema);
      return;
    }
    setState(() {
      _inCorso = true;
      _errore = null;
    });
    try {
      await widget.dip.agenda.salvaFinestra(widget.pazienteId, f);
      if (!mounted) return;
      Navigator.of(context).pop(f);
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() {
        _inCorso = false;
        _errore = e.messaggio;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Finestra di prenotazione', style: testo.titleLarge),
            const SizedBox(height: 12),
            RigaElenco(
              key: const Key('finestra-dal'),
              titolo: 'Dal',
              sottotitolo: FormatoAgenda.dataLunga(_dal),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _inCorso ? null : () => _scegli(dal: true),
            ),
            RigaElenco(
              key: const Key('finestra-al'),
              titolo: 'Al',
              sottotitolo: FormatoAgenda.dataLunga(_al),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _inCorso ? null : () => _scegli(dal: false),
            ),
            const SizedBox(height: 8),
            if (_errore != null) ...[
              MessaggioErrore(
                messaggio: _errore!,
                onRiprova: _inCorso ? null : _salva,
              ),
              const SizedBox(height: 8),
            ],
            PulsantePrimario(
              key: const Key('salva-finestra'),
              etichetta: 'Salva finestra',
              inCorso: _inCorso,
              onPressed: _salva,
            ),
          ],
        ),
      ),
    );
  }
}
