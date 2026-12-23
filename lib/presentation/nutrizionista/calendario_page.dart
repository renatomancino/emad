import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../../core/dipendenze.dart';
import '../../core/router/rotte.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/piano_alimentare.dart' show GiorniSettimana;
import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import '../../domain/regole/slot.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/campanella.dart';
import '../comuni/formato_agenda.dart';
import '../comuni/segnaposto_page.dart';
import '../comuni/stati_view.dart';
import 'visita_sheet.dart';

/// Calendario del nutrizionista (UC_GV_1, UC_GV_2, RF_GV_1-RF_GV_4): vista
/// settimanale (predefinita) e mensile, visite colorate per stato, slot
/// liberi tratteggiati; un tocco su uno slot fissa una visita, uno su una
/// visita ne apre il dettaglio (sposta, annulla, segna svolta). Si può
/// filtrare per paziente. Giorni e orari sono sempre di Roma.
class CalendarioPage extends StatefulWidget {
  const CalendarioPage({
    super.key,
    required this.dip,
    this.pazienteId,
    this.adesso = DateTime.now,
  });

  final Dipendenze dip;

  /// Filtro iniziale (da "Fissa visita" nella scheda del paziente).
  final String? pazienteId;
  final DateTime Function() adesso;

  @override
  State<CalendarioPage> createState() => _CalendarioPageState();
}

enum _Vista { settimana, mese }

class _CalendarioPageState extends State<CalendarioPage> {
  _Vista _vista = _Vista.settimana;
  late DateTime _ancora;
  String? _filtro;

  DisponibilitaSettimanale _disp = const DisponibilitaSettimanale();
  List<Visita> _visite = const [];
  List<PazienteElenco> _pazienti = const [];
  bool _caricamento = true;
  String? _errore;

  DateTime get _oggi => dataRoma(widget.adesso());

  @override
  void initState() {
    super.initState();
    _filtro = widget.pazienteId;
    _ancora = lunediDellaSettimana(_oggi);
    widget.dip.agenda.addListener(_aggiornaInSilenzio);
    _carica();
  }

  @override
  void didUpdateWidget(CalendarioPage vecchio) {
    super.didUpdateWidget(vecchio);
    if (vecchio.pazienteId != widget.pazienteId) {
      setState(() => _filtro = widget.pazienteId);
    }
  }

  @override
  void dispose() {
    widget.dip.agenda.removeListener(_aggiornaInSilenzio);
    super.dispose();
  }

  void _aggiornaInSilenzio() => unawaited(_carica(silenzioso: true));

  /// Primo e ultimo giorno mostrati (un mese intero a settimane complete).
  (DateTime, DateTime) get _periodo {
    if (_vista == _Vista.settimana) {
      return (_ancora, DateTime(_ancora.year, _ancora.month, _ancora.day + 6));
    }
    final primo = DateTime(_ancora.year, _ancora.month, 1);
    final ultimo = DateTime(_ancora.year, _ancora.month + 1, 0);
    return (
      lunediDellaSettimana(primo),
      DateTime(ultimo.year, ultimo.month, ultimo.day + (7 - ultimo.weekday)),
    );
  }

  Future<void> _carica({bool silenzioso = false}) async {
    if (!silenzioso) {
      setState(() {
        _caricamento = true;
        _errore = null;
      });
    }
    try {
      // Le visite già finite diventano Svolte (SCD_2) prima di mostrarle.
      await widget.dip.agenda.segnaVisiteSvolte();
      final (da, a) = _periodo;
      final r = await Future.wait<Object>([
        widget.dip.agenda.disponibilita(),
        widget.dip.agenda.visite(da: da, a: a),
        widget.dip.pazienti.elencoPazienti(),
      ]);
      if (!mounted) return;
      setState(() {
        _disp = r[0] as DisponibilitaSettimanale;
        _visite = r[1] as List<Visita>;
        _pazienti = r[2] as List<PazienteElenco>;
        _caricamento = false;
        _errore = null;
      });
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() {
        _errore = e.messaggio;
        _caricamento = false;
      });
    }
  }

  String _nome(String pazienteId) {
    for (final p in _pazienti) {
      if (p.id == pazienteId) return p.nome;
    }
    return 'Paziente';
  }

  List<Visita> get _visibili => [
    for (final v in _visite)
      if (_filtro == null || v.pazienteId == _filtro) v,
  ];

  // ---------------------------------------------------------------- navigazione

  void _sposta(int passo) {
    setState(() {
      _ancora = _vista == _Vista.settimana
          ? DateTime(_ancora.year, _ancora.month, _ancora.day + 7 * passo)
          : DateTime(_ancora.year, _ancora.month + passo, 1);
    });
    _carica();
  }

  void _oggiClick() {
    setState(() {
      _ancora = _vista == _Vista.settimana
          ? lunediDellaSettimana(_oggi)
          : DateTime(_oggi.year, _oggi.month, 1);
    });
    _carica();
  }

  void _cambiaVista(_Vista v) {
    if (v == _vista) return;
    setState(() {
      _vista = v;
      _ancora = v == _Vista.settimana
          ? lunediDellaSettimana(
              _ancora.month == _oggi.month && _ancora.year == _oggi.year
                  ? _oggi
                  : _ancora,
            )
          : DateTime(_ancora.year, _ancora.month, 1);
    });
    _carica();
  }

  void _apriSettimanaDel(DateTime giorno) {
    setState(() {
      _vista = _Vista.settimana;
      _ancora = lunediDellaSettimana(giorno);
    });
    _carica();
  }

  // -------------------------------------------------------------------- azioni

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

  DateTime _inizioPredefinito() {
    final (da, a) = _periodo;
    final oggi = _oggi;
    final primoGiorno = da.isBefore(oggi) ? oggi : da;
    final slot = generaSlot(
      disponibilita: _disp,
      occupati: [
        for (final v in _visite)
          if (v.attiva) v.intervallo,
      ],
      da: primoGiorno,
      a: a.isBefore(primoGiorno) ? primoGiorno : a,
      adesso: widget.adesso(),
    );
    if (slot.isNotEmpty) return slot.first.inizio;
    return istanteRoma(oggi.year, oggi.month, oggi.day + 1, 9, 0) ??
        widget.adesso().add(const Duration(days: 1));
  }

  Future<void> _fissa(DateTime inizio) async {
    final salvato = await apriFissaVisita(
      context,
      dip: widget.dip,
      pazienti: _pazienti,
      disponibilita: _disp,
      visite: _visite,
      inizioIniziale: inizio,
      adesso: widget.adesso,
      pazienteId: _filtro,
    );
    if (salvato == true && mounted) {
      _avviso('Visita salvata.');
      unawaited(_carica(silenzioso: true));
    }
  }

  Future<void> _apriVisita(Visita v) async {
    final nome = _nome(v.pazienteId);
    final attivo = _pazienti.any(
      (p) => p.id == v.pazienteId && p.stato == StatoPaziente.attivo,
    );
    final azione = await apriDettaglioVisita(
      context,
      visita: v,
      nomePaziente: nome,
      adesso: widget.adesso(),
      pazienteAttivo: attivo,
    );
    if (azione == null || !mounted) return;
    switch (azione) {
      case AzioneVisita.apriPaziente:
        context.push(Rotte.nutDettaglio(v.pazienteId), extra: nome);
      case AzioneVisita.sposta:
        final salvato = await apriFissaVisita(
          context,
          dip: widget.dip,
          pazienti: _pazienti,
          disponibilita: _disp,
          visite: _visite,
          inizioIniziale: v.inizio,
          adesso: widget.adesso,
          daSpostare: v,
        );
        if (salvato == true && mounted) {
          _avviso('Visita spostata.');
          unawaited(_carica(silenzioso: true));
        }
      case AzioneVisita.annulla:
        await _annulla(v, nome);
      case AzioneVisita.svolta:
        await _eseguiConRiprova(
          () => widget.dip.agenda.segnaSvolta(v.id),
          'Visita segnata come svolta.',
        );
    }
  }

  Future<void> _annulla(Visita v, String nome) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('dialogo-annulla-visita'),
        title: const Text('Annullare la visita?'),
        content: Text(
          'La visita di $nome del ${FormatoAgenda.conOra(v.inizio)} verrà '
          'annullata e lo slot tornerà libero. Il paziente riceverà un avviso.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No, tienila'),
          ),
          FilledButton(
            key: const Key('conferma-annulla-visita'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Annulla visita'),
          ),
        ],
      ),
    );
    if (conferma != true || !mounted) return;
    await _eseguiConRiprova(
      () => widget.dip.agenda.annulla(v.id),
      'Visita annullata.',
    );
  }

  Future<void> _eseguiConRiprova(
    Future<void> Function() operazione,
    String esito,
  ) async {
    try {
      await operazione();
      if (!mounted) return;
      _avviso(esito);
      unawaited(_carica(silenzioso: true));
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      _avviso(e.messaggio, riprova: () => _eseguiConRiprova(operazione, esito));
    }
  }

  // ------------------------------------------------------------------ interfaccia

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: IntestazioneSezione(
        titolo: Testi.calendario,
        sottotitolo: 'Visite e orari liberi',
        azioni: [
          Campanella(
            repository: widget.dip.notifiche,
            rotta: Rotte.nutNotifiche,
          ),
        ],
      ),
      floatingActionButton: _caricamento || _errore != null
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fissa-visita',
              key: const Key('nuova-visita'),
              onPressed: () => _fissa(_inizioPredefinito()),
              icon: const Icon(Icons.add),
              label: const Text('Fissa visita'),
            ),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    if (_caricamento && _visite.isEmpty && _errore == null) {
      return const CaricamentoView();
    }
    if (_errore != null) {
      return ErroreView(messaggio: _errore!, onRiprova: _carica);
    }
    if (_disp.vuota && _visite.isEmpty) {
      return StatoVuotoView(
        icona: Icons.event_busy_outlined,
        titolo: 'Nessuna visita',
        messaggio:
            'Nessuna visita: imposta la disponibilità per far comparire gli '
            'orari liberi e permettere ai pazienti di prenotare.',
        etichettaAzione: 'Imposta la disponibilità',
        onAzione: () => context.push(Rotte.nutDisponibilita),
      );
    }
    return Column(
      children: [
        _barra(),
        Expanded(child: _vista == _Vista.settimana ? _settimana() : _mese()),
      ],
    );
  }

  Widget _barra() {
    final testo = Theme.of(context).textTheme;
    final (da, a) = _periodo;
    final titolo = _vista == _Vista.settimana
        ? FormatoAgenda.settimana(da)
        : FormatoAgenda.mese(_ancora);
    final nomeFiltro = _filtro == null ? 'Tutti i pazienti' : _nome(_filtro!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('precedente'),
                tooltip: _vista == _Vista.settimana
                    ? 'Settimana precedente'
                    : 'Mese precedente',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _sposta(-1),
              ),
              Expanded(
                child: Text(
                  titolo,
                  key: const Key('titolo-periodo'),
                  textAlign: TextAlign.center,
                  style: testo.titleMedium,
                ),
              ),
              IconButton(
                key: const Key('successivo'),
                tooltip: _vista == _Vista.settimana
                    ? 'Settimana successiva'
                    : 'Mese successivo',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _sposta(1),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                key: const Key('vista-settimana'),
                label: const Text('Settimana'),
                selected: _vista == _Vista.settimana,
                showCheckmark: false,
                onSelected: (_) => _cambiaVista(_Vista.settimana),
              ),
              ChoiceChip(
                key: const Key('vista-mese'),
                label: const Text('Mese'),
                selected: _vista == _Vista.mese,
                showCheckmark: false,
                onSelected: (_) => _cambiaVista(_Vista.mese),
              ),
              ActionChip(
                key: const Key('oggi'),
                label: const Text('Oggi'),
                onPressed: _oggiClick,
              ),
              PopupMenuButton<String?>(
                key: const Key('filtro-paziente'),
                tooltip: 'Filtra per paziente',
                onSelected: (id) {
                  setState(() => _filtro = id);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem<String?>(
                    key: Key('filtro-tutti'),
                    value: null,
                    child: Text('Tutti i pazienti'),
                  ),
                  for (final p in _pazienti)
                    if (p.stato == StatoPaziente.attivo)
                      PopupMenuItem<String?>(
                        key: Key('filtro-${p.id}'),
                        value: p.id,
                        child: Text(p.nome),
                      ),
                ],
                child: Chip(
                  avatar: const Icon(Icons.filter_list, size: 18),
                  label: Text(nomeFiltro, key: const Key('nome-filtro')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- vista settimana

  Widget _settimana() {
    final visite = _visibili;
    final occupati = [
      for (final v in _visite)
        if (v.attiva) v.intervallo,
    ];
    final giorni = [
      for (var i = 0; i < 7; i++)
        DateTime(_ancora.year, _ancora.month, _ancora.day + i),
    ];
    final adesso = widget.adesso();
    return ListView(
      key: const Key('vista-settimanale'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        for (final g in giorni)
          _GiornoSettimana(
            giorno: g,
            oggi: g == _oggi,
            ricevi: _disp.delGiorno(g.weekday).isNotEmpty,
            visite: [
              for (final v in visite)
                if (dataRoma(v.inizio) == g) v,
            ]..sort((x, y) => x.inizio.compareTo(y.inizio)),
            slotLiberi: g.isBefore(_oggi)
                ? const []
                : generaSlot(
                    disponibilita: _disp,
                    occupati: occupati,
                    da: g,
                    a: g,
                    adesso: adesso,
                  ),
            nome: _nome,
            onVisita: _apriVisita,
            onSlot: (s) => _fissa(s.inizio),
          ),
      ],
    );
  }

  // ------------------------------------------------------------------ vista mese

  Widget _mese() {
    final (da, a) = _periodo;
    final settimane = (a.difference(da).inDays + 1) ~/ 7;
    final visite = _visibili;
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return ListView(
      key: const Key('vista-mensile'),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
      children: [
        Row(
          children: [
            for (var i = 1; i <= 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    GiorniSettimana.abbreviato(i),
                    style: testo.labelSmall?.copyWith(color: c.testoSecondario),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var s = 0; s < settimane; s++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _CellaGiorno(
                    giorno: DateTime(da.year, da.month, da.day + s * 7 + i),
                    delMese:
                        DateTime(da.year, da.month, da.day + s * 7 + i).month ==
                        _ancora.month,
                    oggi:
                        DateTime(da.year, da.month, da.day + s * 7 + i) ==
                        _oggi,
                    visite: [
                      for (final v in visite)
                        if (v.attiva &&
                            dataRoma(v.inizio) ==
                                DateTime(da.year, da.month, da.day + s * 7 + i))
                          v,
                    ],
                    onTap: _apriSettimanaDel,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Un giorno della vista settimanale: visite (colorate per stato) e slot
/// liberi (tratteggiati).
class _GiornoSettimana extends StatelessWidget {
  const _GiornoSettimana({
    required this.giorno,
    required this.oggi,
    required this.ricevi,
    required this.visite,
    required this.slotLiberi,
    required this.nome,
    required this.onVisita,
    required this.onSlot,
  });

  final DateTime giorno;
  final bool oggi;
  final bool ricevi;
  final List<Visita> visite;
  final List<Slot> slotLiberi;
  final String Function(String) nome;
  final ValueChanged<Visita> onVisita;
  final ValueChanged<Slot> onSlot;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        key: Key('giorno-${giorno.year}-${giorno.month}-${giorno.day}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            FormatoAgenda.dataLunga(giorno) + (oggi ? ' · oggi' : ''),
            style: testo.titleSmall?.copyWith(
              color: oggi ? c.primario : c.testo,
              fontWeight: oggi ? FontWeight.w700 : null,
            ),
          ),
          const SizedBox(height: 6),
          if (visite.isEmpty && slotLiberi.isEmpty)
            Text(
              ricevi ? 'Nessuna visita' : 'Non ricevi',
              style: testo.bodySmall?.copyWith(color: c.testoSecondario),
            ),
          for (final v in visite)
            _RigaVisita(
              visita: v,
              nome: nome(v.pazienteId),
              onTap: () => onVisita(v),
            ),
          if (slotLiberi.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in slotLiberi)
                  _SlotLibero(slot: s, onTap: () => onSlot(s)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RigaVisita extends StatelessWidget {
  const _RigaVisita({
    required this.visita,
    required this.nome,
    required this.onTap,
  });

  final Visita visita;
  final String nome;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final (sfondo, colore, etichetta) = aspettoVisita(context, visita);
    final annullata = visita.stato == StatoVisita.annullata;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: sfondo,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: Key('visita-${visita.id}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Text(
                  FormatoAgenda.fasciaOraria(visita.intervallo),
                  style: testo.labelLarge?.copyWith(
                    color: colore,
                    decoration: annullata ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nome,
                        overflow: TextOverflow.ellipsis,
                        style: testo.bodyMedium?.copyWith(
                          decoration: annullata
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      // Lo stato è anche a parole, non solo a colore
                      // (RNF_U_3).
                      Text(
                        etichetta,
                        style: testo.labelSmall?.copyWith(color: colore),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SlotLibero extends StatelessWidget {
  const _SlotLibero({required this.slot, required this.onTap});

  final Slot slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final testo = Theme.of(context).textTheme;
    final ora = FormatoAgenda.ora(slot.inizio);
    return Semantics(
      button: true,
      label: 'Slot libero alle $ora: fissa una visita',
      child: InkWell(
        key: Key('slot-${slot.inizio.millisecondsSinceEpoch}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: CustomPaint(
          painter: _BordoTratteggiato(c.bordoCampo),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              ora,
              style: testo.labelLarge?.copyWith(color: c.testoSecondario),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rettangolo arrotondato tratteggiato: "orario libero".
class _BordoTratteggiato extends CustomPainter {
  _BordoTratteggiato(this.colore);

  final Color colore;

  @override
  void paint(Canvas canvas, Size size) {
    final pennello = Paint()
      ..color = colore
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final percorso = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)),
      );
    for (final metrica in percorso.computeMetrics()) {
      var d = 0.0;
      while (d < metrica.length) {
        canvas.drawPath(metrica.extractPath(d, d + 4), pennello);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_BordoTratteggiato vecchio) => vecchio.colore != colore;
}

/// Cella di un giorno nella vista mensile: numero e pallini delle visite.
class _CellaGiorno extends StatelessWidget {
  const _CellaGiorno({
    required this.giorno,
    required this.delMese,
    required this.oggi,
    required this.visite,
    required this.onTap,
  });

  final DateTime giorno;
  final bool delMese;
  final bool oggi;
  final List<Visita> visite;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return Semantics(
      button: true,
      label:
          '${FormatoAgenda.dataLunga(giorno)}: '
          '${visite.isEmpty ? 'nessuna visita' : '${visite.length} visite'}',
      child: InkWell(
        key: Key('cella-${giorno.year}-${giorno.month}-${giorno.day}'),
        onTap: () => onTap(giorno),
        child: Container(
          height: 64,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: oggi ? c.primarioTonale : null,
            border: Border.all(color: oggi ? c.primario : c.bordo),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${giorno.day}',
                style: testo.bodyMedium?.copyWith(
                  color: delMese
                      ? c.testo
                      : c.testoSecondario.withValues(alpha: .5),
                  fontWeight: oggi ? FontWeight.w700 : null,
                ),
              ),
              const SizedBox(height: 4),
              if (visite.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: ShapeDecoration(
                    color: c.primario,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    '${visite.length}',
                    style: testo.labelSmall?.copyWith(color: c.sulPrimario),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
