import 'package:material_ui/material_ui.dart';

import '../../core/dipendenze.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import '../../domain/regole/slot.dart';
import '../../domain/regole/visite.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/componenti.dart';
import '../comuni/controlli.dart';
import '../comuni/formato_agenda.dart';

/// Cosa il nutrizionista ha scelto dal dettaglio di una visita.
enum AzioneVisita { sposta, annulla, svolta, apriPaziente }

/// Colore e testo dello stato di una visita, per il calendario e il dettaglio.
(Color sfondo, Color testo, String etichetta) aspettoVisita(
  BuildContext context,
  Visita v,
) {
  final c = context.colori;
  return switch (v.stato) {
    StatoVisita.fissata => (c.primarioTonale, c.primario, 'Fissata'),
    StatoVisita.prenotata => (
      c.accentoTonale,
      c.accento,
      'Prenotata dal paziente',
    ),
    StatoVisita.svolta => (c.bordo, c.testoSecondario, 'Svolta'),
    StatoVisita.annullata => (c.erroreTonale, c.errore, 'Annullata'),
  };
}

/// Dettaglio di una visita con le azioni consentite dal suo stato (SCD_2,
/// RF_GV_4): Sposta/Annulla se è ancora attiva e futura, "Segna svolta" se è
/// già iniziata.
Future<AzioneVisita?> apriDettaglioVisita(
  BuildContext context, {
  required Visita visita,
  required String nomePaziente,
  required DateTime adesso,
  bool pazienteAttivo = true,
}) {
  return showModalBottomSheet<AzioneVisita>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) {
      final testo = Theme.of(ctx).textTheme;
      final (sfondo, colore, etichetta) = aspettoVisita(ctx, visita);
      final futura = visita.futura(adesso);
      final modificabile =
          visita.attiva && futura && !visita.inizio.isBefore(adesso);
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            key: const Key('dettaglio-visita'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nomePaziente, style: testo.titleLarge),
              const SizedBox(height: 4),
              Text(
                '${FormatoAgenda.lungaConOra(visita.inizio)} '
                '(${visita.durataMin} min)',
                key: const Key('dettaglio-quando'),
                style: testo.bodyLarge,
              ),
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: sfondo,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    etichetta,
                    key: const Key('dettaglio-stato'),
                    style: testo.labelLarge?.copyWith(color: colore),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (visita.attiva && pazienteAttivo) ...[
                if (modificabile) ...[
                  FilledButton.icon(
                    key: const Key('azione-sposta'),
                    onPressed: () => Navigator.pop(ctx, AzioneVisita.sposta),
                    icon: const Icon(Icons.event_repeat),
                    label: const Text('Sposta'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('azione-annulla'),
                    onPressed: () => Navigator.pop(ctx, AzioneVisita.annulla),
                    icon: const Icon(Icons.event_busy),
                    label: const Text('Annulla visita'),
                  ),
                ],
                if (puoSegnareSvolta(visita, adesso)) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    key: const Key('azione-svolta'),
                    onPressed: () => Navigator.pop(ctx, AzioneVisita.svolta),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Segna svolta'),
                  ),
                ],
              ],
              TextButton(
                key: const Key('azione-paziente'),
                onPressed: () => Navigator.pop(ctx, AzioneVisita.apriPaziente),
                child: const Text('Apri la scheda del paziente'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Fissa o sposta una visita (UC_GV_1, RF_GV_4). Restituisce `true` se è
/// stata salvata. Se il paziente ha già una visita futura propone di
/// spostarla; un orario fuori disponibilità è consentito con un avviso.
Future<bool?> apriFissaVisita(
  BuildContext context, {
  required Dipendenze dip,
  required List<PazienteElenco> pazienti,
  required DisponibilitaSettimanale disponibilita,
  required List<Visita> visite,
  required DateTime inizioIniziale,
  required DateTime Function() adesso,
  String? pazienteId,
  Visita? daSpostare,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _FissaVisitaSheet(
      dip: dip,
      pazienti: pazienti,
      disponibilita: disponibilita,
      visite: visite,
      inizioIniziale: inizioIniziale,
      adesso: adesso,
      pazienteId: pazienteId,
      daSpostare: daSpostare,
    ),
  );
}

class _FissaVisitaSheet extends StatefulWidget {
  const _FissaVisitaSheet({
    required this.dip,
    required this.pazienti,
    required this.disponibilita,
    required this.visite,
    required this.inizioIniziale,
    required this.adesso,
    required this.pazienteId,
    required this.daSpostare,
  });

  final Dipendenze dip;
  final List<PazienteElenco> pazienti;
  final DisponibilitaSettimanale disponibilita;
  final List<Visita> visite;
  final DateTime inizioIniziale;
  final DateTime Function() adesso;
  final String? pazienteId;
  final Visita? daSpostare;

  @override
  State<_FissaVisitaSheet> createState() => _FissaVisitaSheetState();
}

class _FissaVisitaSheetState extends State<_FissaVisitaSheet> {
  late DateTime _data = dataRoma(widget.inizioIniziale);
  late int _minuti = minutiDelGiornoRoma(widget.inizioIniziale);
  late String? _paziente = widget.pazienteId;
  bool _inCorso = false;
  String? _errore;

  bool get _sposta => widget.daSpostare != null;

  DateTime? get _inizio => istanteRoma(
    _data.year,
    _data.month,
    _data.day,
    _minuti ~/ 60,
    _minuti % 60,
  );

  /// L'orario scelto coincide con uno slot della disponibilità (libero)?
  bool get _inDisponibilita {
    final i = _inizio;
    if (i == null) return false;
    final occupati = [
      for (final v in widget.visite)
        if (v.attiva && v.id != widget.daSpostare?.id) v.intervallo,
    ];
    return generaSlot(
      disponibilita: widget.disponibilita,
      occupati: occupati,
      da: _data,
      a: _data,
    ).any((s) => s.inizio.isAtSameMomentAs(i));
  }

  Future<void> _scegliData() async {
    final oggi = dataRoma(widget.adesso());
    final scelta = await showDatePicker(
      context: context,
      initialDate: _data.isBefore(oggi) ? oggi : _data,
      firstDate: oggi,
      lastDate: DateTime(oggi.year + 2, oggi.month, oggi.day),
      helpText: 'Giorno della visita',
    );
    if (scelta == null) return;
    setState(() {
      _data = DateTime(scelta.year, scelta.month, scelta.day);
      _errore = null;
    });
  }

  Future<void> _scegliOra() async {
    final scelta = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minuti ~/ 60, minute: _minuti % 60),
      helpText: 'Ora della visita',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (scelta == null) return;
    setState(() {
      _minuti = scelta.hour * 60 + scelta.minute;
      _errore = null;
    });
  }

  Future<void> _salva() async {
    final inizio = _inizio;
    if (inizio == null) {
      setState(() => _errore = 'Quell\'ora non esiste (cambio ora legale).');
      return;
    }
    if (!_sposta && _paziente == null) {
      setState(() => _errore = 'Scegli il paziente.');
      return;
    }
    setState(() {
      _inCorso = true;
      _errore = null;
    });
    try {
      if (_sposta) {
        await widget.dip.agenda.sposta(widget.daSpostare!.id, inizio);
      } else {
        await widget.dip.agenda.fissa(pazienteId: _paziente!, inizio: inizio);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      if (e.codice == 'CN004' && !_sposta) {
        setState(() => _inCorso = false);
        await _offriSpostamento(inizio);
        return;
      }
      setState(() {
        _inCorso = false;
        _errore = e.messaggio;
      });
    }
  }

  /// Il paziente ha già una visita futura (SCD_2): invece di un errore
  /// secco si propone di spostare quella a questo orario.
  Future<void> _offriSpostamento(DateTime nuovoInizio) async {
    final agenda = widget.dip.agenda;
    Visita? esistente;
    try {
      esistente = prossimaVisita(
        await agenda.visitePaziente(_paziente!),
        widget.adesso(),
      );
    } on ErroreOperazione catch (e) {
      if (mounted) setState(() => _errore = e.messaggio);
      return;
    }
    if (!mounted) return;
    if (esistente == null) {
      setState(
        () => _errore =
            'Il paziente ha già una visita futura: una sola alla '
            'volta.',
      );
      return;
    }
    final quando = FormatoAgenda.conOra(esistente.inizio);
    final sposta = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dialogo-sposta-esistente'),
        title: const Text('Il paziente ha già una visita'),
        content: Text(
          'Ha una visita fissata per $quando: se ne può avere una sola alla '
          'volta. Vuoi spostarla a ${FormatoAgenda.conOra(nuovoInizio)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          FilledButton(
            key: const Key('conferma-sposta-esistente'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sposta la visita'),
          ),
        ],
      ),
    );
    if (sposta != true || !mounted) return;
    setState(() => _inCorso = true);
    try {
      await agenda.sposta(esistente.id, nuovoInizio);
      if (!mounted) return;
      Navigator.of(context).pop(true);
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
    final c = context.colori;
    final inizio = _inizio;
    final fuori = inizio != null && !_inDisponibilita;
    final attivi = [
      for (final p in widget.pazienti)
        if (p.stato == StatoPaziente.attivo) p,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('fissa-visita-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _sposta ? 'Sposta visita' : 'Fissa visita',
              style: testo.titleLarge,
            ),
            const SizedBox(height: 12),
            if (!_sposta) ...[
              Text('Paziente', style: testo.labelLarge),
              const SizedBox(height: 8),
              if (attivi.isEmpty)
                Text(
                  'Non hai pazienti attivi: invita un paziente per fissargli '
                  'una visita.',
                  style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in attivi)
                      ChoiceChip(
                        key: Key('scelta-paziente-${p.id}'),
                        label: Text(p.nome),
                        selected: _paziente == p.id,
                        showCheckmark: false,
                        onSelected: _inCorso
                            ? null
                            : (_) => setState(() {
                                _paziente = p.id;
                                _errore = null;
                              }),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Ora: ${FormatoAgenda.conOra(widget.daSpostare!.inizio)}',
                  style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
                ),
              ),
            RigaElenco(
              key: const Key('visita-giorno'),
              titolo: 'Giorno',
              sottotitolo: FormatoAgenda.dataLunga(_data),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _inCorso ? null : _scegliData,
            ),
            RigaElenco(
              key: const Key('visita-ora'),
              titolo: 'Ora',
              sottotitolo:
                  '${(_minuti ~/ 60).toString().padLeft(2, '0')}:'
                  '${(_minuti % 60).toString().padLeft(2, '0')} '
                  '(${widget.disponibilita.durataMin} min)',
              trailing: const Icon(Icons.schedule),
              onTap: _inCorso ? null : _scegliOra,
            ),
            if (fuori) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: c.avviso, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Questo orario è fuori dalla tua disponibilità o già '
                      'occupato: puoi fissarlo comunque, se è libero.',
                      key: const Key('avviso-fuori-disponibilita'),
                      style: testo.bodyMedium?.copyWith(color: c.avviso),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (_errore != null) ...[
              MessaggioErrore(
                messaggio: _errore!,
                onRiprova: _inCorso ? null : _salva,
              ),
              const SizedBox(height: 8),
            ],
            PulsantePrimario(
              key: const Key('conferma-visita'),
              etichetta: _sposta ? 'Sposta visita' : 'Fissa visita',
              inCorso: _inCorso,
              onPressed: attivi.isEmpty && !_sposta ? null : _salva,
            ),
          ],
        ),
      ),
    );
  }
}
