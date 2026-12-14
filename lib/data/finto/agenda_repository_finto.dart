import '../../domain/modelli/notifica.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/profilo.dart';
import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import '../../domain/regole/slot.dart';
import '../../domain/regole/visite.dart';
import '../../domain/repository/agenda_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import 'notifiche_finte.dart';
import 'pazienti_repository_finto.dart';

/// Agenda in memoria (test e `CENATO_RUOLO_FINTO`) con le stesse regole della
/// migrazione 015: transizioni SCD_2, slot unico, una sola visita futura,
/// finestra di prenotazione, termine delle 24 ore, avvisi e visite annullate
/// all'archiviazione. Un solo utente alla volta, come nelle altre finte.
class AgendaRepositoryFinto extends AgendaRepository {
  AgendaRepositoryFinto({
    required this.dati,
    required this.notifiche,
    required this.mioPazienteId,
    DateTime Function()? adesso,
  }) : adesso = adesso ?? DateTime.now;

  final DatiFinti dati;
  final NotificheRepositoryFinto notifiche;

  /// Id della riga `pazienti` del paziente simulato.
  final String Function() mioPazienteId;
  DateTime Function() adesso;

  /// Con `true` ogni operazione fallisce come un errore di rete.
  bool nonRaggiungibile = false;

  /// Attesa prima di rispondere (per provare "salvataggio in corso").
  Duration ritardo = Duration.zero;

  DisponibilitaSettimanale _disponibilita = const DisponibilitaSettimanale();
  final List<Visita> _visite = [];
  final Map<String, FinestraPrenotazione> _finestre = {};
  int _contatore = 0;

  /// Visite di altri pazienti dello stesso nutrizionista che occupano slot
  /// ma non compaiono nelle liste (per provare lo scontro, RNF_A_6).
  final List<Intervallo> occupatiDaAltri = [];

  List<Visita> get tutte => List.unmodifiable(_visite);

  Future<void> _rete() async {
    if (ritardo > Duration.zero) await Future<void>.delayed(ritardo);
    if (nonRaggiungibile) {
      throw const ErroreOperazione(
        'Connessione non riuscita. Controlla la rete e riprova.',
        codice: 'rete',
      );
    }
  }

  static ErroreOperazione _errore(String codice, String messaggio) =>
      ErroreOperazione(messaggio, codice: codice);

  PazienteElenco? _paziente(String id) =>
      dati.pazienti.where((p) => p.id == id).firstOrNull;

  // --- Preparazione dei dati (test e demo) ---------------------------------------

  void impostaDisponibilita(DisponibilitaSettimanale d) {
    _disponibilita = d;
  }

  void impostaFinestra(String pazienteId, FinestraPrenotazione? f) {
    if (f == null) {
      _finestre.remove(pazienteId);
    } else {
      _finestre[pazienteId] = f;
    }
  }

  /// Aggiunge una visita già pronta (senza avvisi), come un inserimento di
  /// sistema. Aggiorna prossima/ultima visita della dashboard.
  Visita precarica({
    required String pazienteId,
    required DateTime inizio,
    int? durataMin,
    StatoVisita stato = StatoVisita.fissata,
    OrigineVisita? origine,
    String? nota,
  }) {
    final v = Visita(
      id: 'v-${++_contatore}',
      pazienteId: pazienteId,
      inizio: inizio,
      durataMin: durataMin ?? _disponibilita.durataMin,
      stato: stato,
      origine:
          origine ??
          (stato == StatoVisita.prenotata
              ? OrigineVisita.paziente
              : OrigineVisita.nutrizionista),
      nota: nota,
    );
    _visite.add(v);
    _sincronizza(pazienteId);
    return v;
  }

  // --- Regole condivise --------------------------------------------------------------

  Visita? _trova(String id) => _visite.where((v) => v.id == id).firstOrNull;

  void _sostituisci(Visita v) {
    final i = _visite.indexWhere((e) => e.id == v.id);
    _visite[i] = v;
    _sincronizza(v.pazienteId);
  }

  /// Tiene allineate le mappe usate dalla dashboard finta e dalle notifiche.
  void _sincronizza(String pazienteId) {
    final ora = adesso();
    final mie = _visite.where((v) => v.pazienteId == pazienteId);
    final prossima = prossimaVisita(mie, ora);
    final ultima = ultimaVisita(mie, ora);
    if (prossima == null) {
      dati.prossimeVisite.remove(pazienteId);
      notifiche.visite.remove(pazienteId);
    } else {
      dati.prossimeVisite[pazienteId] = prossima.inizio;
      notifiche.visite[pazienteId] = prossima.inizio;
    }
    if (ultima == null) {
      dati.ultimeVisite.remove(pazienteId);
    } else {
      dati.ultimeVisite[pazienteId] = ultima.inizio;
    }
  }

  bool _occupato(Intervallo i, {String? tranne}) =>
      occupatiDaAltri.any(i.sovrapposto) ||
      _visite.any((v) => v.attiva && v.id != tranne && v.intervallo.sovrapposto(i));

  bool _haVisitaFutura(String pazienteId, {String? tranne}) => _visite.any(
    (v) => v.pazienteId == pazienteId && v.id != tranne && v.futura(adesso()),
  );

  void _passato(DateTime inizio) {
    if (!inizio.isAfter(adesso())) {
      throw _errore('CN005', 'Scegli una data e un\'ora future.');
    }
  }

  /// Come `privato.verifica_slot`: lo slot deve esistere nella disponibilità.
  void _verificaSlot(DateTime inizio) {
    final giorno = dataRoma(inizio);
    final esiste = generaSlot(
      disponibilita: _disponibilita,
      occupati: const [],
      da: giorno,
      a: giorno,
    ).any((s) => s.inizio.isAtSameMomentAs(inizio));
    if (!esiste) {
      throw _errore(
        'CN005',
        'L\'orario scelto non è tra gli slot di ricevimento del nutrizionista.',
      );
    }
  }

  void _verificaFinestra(String pazienteId, DateTime inizio) {
    final f = _finestre[pazienteId];
    final giorno = dataRoma(inizio);
    if (f == null || giorno.isBefore(f.dal) || giorno.isAfter(f.al)) {
      throw _errore('CN005', 'La data è fuori dalla tua finestra di prenotazione.');
    }
  }

  void _avvisa(Ruolo per, TipoNotifica tipo, String titolo, Visita v) =>
      notifiche.aggiungi(
        per,
        tipo,
        titolo,
        riferimento: {'visita_id': v.id, 'paziente_id': v.pazienteId},
      );

  /// Gli avvisi di `privato.notifica_visita`: [dalNutrizionista] dice chi ha
  /// fatto la modifica.
  void _avvisaCambio(Visita v, {required bool dalNutrizionista}) {
    final quando = testoQuandoVisita(v.inizio);
    final pazienteAttivo =
        _paziente(v.pazienteId)?.stato == StatoPaziente.attivo;
    if (v.stato == StatoVisita.annullata) {
      if (dalNutrizionista) {
        if (pazienteAttivo) {
          _avvisa(
            Ruolo.paziente,
            TipoNotifica.visitaAnnullata,
            'Il tuo nutrizionista ha annullato la visita del $quando',
            v,
          );
        }
      } else {
        _avvisa(
          Ruolo.nutrizionista,
          TipoNotifica.visitaAnnullata,
          'Un paziente ha annullato la visita del $quando',
          v,
        );
      }
    }
  }

  /// Annulla le visite future di un paziente (archiviazione o scollegamento,
  /// SCD_2); [dalPaziente] dice chi ha causato l'annullamento.
  void annullaFuture(String pazienteId, {required bool dalPaziente}) {
    for (final v in List.of(_visite)) {
      if (v.pazienteId != pazienteId || !v.attiva || !v.inizio.isAfter(adesso())) {
        continue;
      }
      final nuova = v.copiaCon(stato: StatoVisita.annullata);
      _sostituisci(nuova);
      _avvisaCambio(nuova, dalNutrizionista: !dalPaziente);
    }
    notifyListeners();
  }

  // --- Nutrizionista -------------------------------------------------------------------

  @override
  Future<DisponibilitaSettimanale> disponibilita() async {
    await _rete();
    return _disponibilita;
  }

  @override
  Future<void> salvaDisponibilita(DisponibilitaSettimanale d) async {
    await _rete();
    final errore = validaFasce(d.fasce);
    if (errore != null) throw _errore('CN014', errore);
    if (d.durataMin < durataVisitaMinima || d.durataMin > durataVisitaMassima) {
      throw _errore(
        'CN014',
        'La durata della visita deve essere tra $durataVisitaMinima e '
        '$durataVisitaMassima minuti.',
      );
    }
    _disponibilita = d;
    notifyListeners();
  }

  @override
  Future<List<Visita>> visite({
    required DateTime da,
    required DateTime a,
    String? pazienteId,
  }) async {
    await _rete();
    final inizio = istanteRoma(da.year, da.month, da.day, 0, 0)!;
    final fine = istanteRoma(a.year, a.month, a.day + 1, 0, 0)!;
    return [
      for (final v in _visite)
        if (v.inizio.isBefore(fine) &&
            v.fine.isAfter(inizio) &&
            (pazienteId == null || v.pazienteId == pazienteId))
          v,
    ]..sort((x, y) => x.inizio.compareTo(y.inizio));
  }

  @override
  Future<List<Visita>> visitePaziente(String pazienteId) async {
    await _rete();
    return [
      for (final v in _visite)
        if (v.pazienteId == pazienteId) v,
    ]..sort((x, y) => y.inizio.compareTo(x.inizio));
  }

  @override
  Future<Visita> fissa({
    required String pazienteId,
    required DateTime inizio,
    int? durataMin,
    String? nota,
  }) async {
    await _rete();
    final p = _paziente(pazienteId);
    if (p == null || p.stato != StatoPaziente.attivo) {
      throw _errore('CN007', 'Il paziente non è tra i tuoi pazienti attivi.');
    }
    _passato(inizio);
    final durata = durataMin ?? _disponibilita.durataMin;
    final intervallo = Intervallo(inizio, inizio.add(Duration(minutes: durata)));
    if (_haVisitaFutura(pazienteId)) {
      throw _errore(
        'CN004',
        'Il paziente ha già una visita futura: spostala o annullala prima di '
        'fissarne un\'altra.',
      );
    }
    if (_occupato(intervallo)) {
      throw _errore('CN003', 'Quell\'orario è già occupato da un\'altra visita.');
    }
    final v = Visita(
      id: 'v-${++_contatore}',
      pazienteId: pazienteId,
      inizio: inizio,
      durataMin: durata,
      stato: StatoVisita.fissata,
      origine: OrigineVisita.nutrizionista,
      nota: nota,
    );
    _visite.add(v);
    _sincronizza(pazienteId);
    _avvisa(
      Ruolo.paziente,
      TipoNotifica.visitaFissata,
      'Il tuo nutrizionista ha fissato una visita: ${testoQuandoVisita(inizio)}',
      v,
    );
    notifyListeners();
    return v;
  }

  @override
  Future<void> sposta(String visitaId, DateTime nuovoInizio) async {
    await _rete();
    final v = _trova(visitaId);
    if (v == null || !v.attiva) {
      throw _errore(
        'CN007',
        'La visita è già conclusa o annullata e non si può più modificare.',
      );
    }
    _passato(nuovoInizio);
    final nuova = v.copiaCon(
      inizio: nuovoInizio,
      stato: statoDopoSpostamentoDelNutrizionista(v.stato),
    );
    if (_occupato(nuova.intervallo, tranne: v.id)) {
      throw _errore('CN003', 'Quell\'orario è già occupato da un\'altra visita.');
    }
    _sostituisci(nuova);
    _avvisa(
      Ruolo.paziente,
      TipoNotifica.visitaSpostata,
      'Il tuo nutrizionista ha spostato la visita: ${testoQuandoVisita(nuovoInizio)}',
      nuova,
    );
    notifyListeners();
  }

  @override
  Future<void> annulla(String visitaId) async {
    await _rete();
    final v = _trova(visitaId);
    if (v == null || !v.attiva) {
      throw _errore(
        'CN007',
        'La visita è già conclusa o annullata e non si può più modificare.',
      );
    }
    final nuova = v.copiaCon(stato: StatoVisita.annullata);
    _sostituisci(nuova);
    _avvisaCambio(nuova, dalNutrizionista: true);
    notifyListeners();
  }

  @override
  Future<void> segnaSvolta(String visitaId) async {
    await _rete();
    final v = _trova(visitaId);
    if (v == null || !v.attiva) {
      throw _errore(
        'CN007',
        'La visita è già conclusa o annullata e non si può più modificare.',
      );
    }
    if (!puoSegnareSvolta(v, adesso())) {
      throw _errore('CN007', 'Una visita futura non si può segnare come svolta.');
    }
    _sostituisci(v.copiaCon(stato: StatoVisita.svolta));
    notifyListeners();
  }

  @override
  Future<FinestraPrenotazione?> finestra(String pazienteId) async {
    await _rete();
    return _finestre[pazienteId];
  }

  @override
  Future<void> salvaFinestra(String pazienteId, FinestraPrenotazione f) async {
    await _rete();
    final p = _paziente(pazienteId);
    if (p == null) {
      throw _errore('CN007', 'Il paziente non è tra i tuoi pazienti.');
    }
    final errore = validaFinestra(f);
    if (errore != null) throw _errore('CN005', errore);
    _finestre[pazienteId] = f;
    notifyListeners();
  }

  @override
  Future<int> segnaVisiteSvolte() async {
    await _rete();
    var n = 0;
    for (final v in List.of(_visite)) {
      if (daSegnareSvolta(v, adesso())) {
        _sostituisci(v.copiaCon(stato: StatoVisita.svolta));
        n++;
      }
    }
    if (n > 0) notifyListeners();
    return n;
  }

  // --- Paziente ------------------------------------------------------------------------------

  @override
  Future<DisponibilitaSettimanale> disponibilitaDelMioNutrizionista() async {
    await _rete();
    return _disponibilita;
  }

  @override
  Future<List<Visita>> mieVisite() => visitePaziente(mioPazienteId());

  @override
  Future<FinestraPrenotazione?> miaFinestra() async {
    await _rete();
    return _finestre[mioPazienteId()];
  }

  @override
  Future<List<Intervallo>> intervalliOccupati({
    required DateTime da,
    required DateTime a,
  }) async {
    await _rete();
    final inizio = istanteRoma(da.year, da.month, da.day, 0, 0)!;
    final fine = istanteRoma(a.year, a.month, a.day + 1, 0, 0)!;
    final tutti = Intervallo(inizio, fine);
    return [
      for (final v in _visite)
        if (v.attiva && v.intervallo.sovrapposto(tutti)) v.intervallo,
      for (final o in occupatiDaAltri)
        if (o.sovrapposto(tutti)) o,
    ];
  }

  @override
  Future<Visita> prenota(DateTime inizio) async {
    await _rete();
    final id = mioPazienteId();
    if (_paziente(id)?.stato != StatoPaziente.attivo) {
      throw _errore(
        'CN007',
        'Per prenotare devi essere collegato a un nutrizionista.',
      );
    }
    _passatoPrenotazione(inizio);
    _verificaFinestra(id, inizio);
    _verificaSlot(inizio);
    if (_haVisitaFutura(id)) {
      throw _errore(
        'CN004',
        'Hai già una visita in programma: annullala prima di prenotarne un\'altra.',
      );
    }
    final intervallo = Intervallo(
      inizio,
      inizio.add(Duration(minutes: _disponibilita.durataMin)),
    );
    if (_occupato(intervallo)) {
      throw _errore('CN003', 'Lo slot non è più disponibile: scegline un altro.');
    }
    final v = Visita(
      id: 'v-${++_contatore}',
      pazienteId: id,
      inizio: inizio,
      durataMin: _disponibilita.durataMin,
      stato: StatoVisita.prenotata,
      origine: OrigineVisita.paziente,
    );
    _visite.add(v);
    _sincronizza(id);
    _avvisa(
      Ruolo.nutrizionista,
      TipoNotifica.visitaPrenotata,
      'Un paziente ha prenotato una visita: ${testoQuandoVisita(inizio)}',
      v,
    );
    notifyListeners();
    return v;
  }

  void _passatoPrenotazione(DateTime inizio) {
    if (!inizio.isAfter(adesso())) {
      throw _errore('CN005', 'Scegli un orario futuro.');
    }
  }

  Visita _miaVisita(String visitaId) {
    final v = _trova(visitaId);
    if (v == null || v.pazienteId != mioPazienteId() || !v.attiva) {
      throw _errore('CN007', 'Visita non trovata o già annullata.');
    }
    return v;
  }

  @override
  Future<void> annullaMia(String visitaId) async {
    await _rete();
    final v = _miaVisita(visitaId);
    if (!pazientePuoModificare(v, adesso())) {
      throw _errore(
        'CN006',
        'Puoi annullare fino a $oreMinimeAnnullamento ore prima: contatta il '
        'nutrizionista.',
      );
    }
    final nuova = v.copiaCon(stato: StatoVisita.annullata);
    _sostituisci(nuova);
    _avvisaCambio(nuova, dalNutrizionista: false);
    notifyListeners();
  }

  @override
  Future<void> spostaMia(String visitaId, DateTime nuovoInizio) async {
    await _rete();
    final v = _miaVisita(visitaId);
    if (!pazientePuoModificare(v, adesso())) {
      throw _errore(
        'CN006',
        'Puoi spostare la visita fino a $oreMinimeAnnullamento ore prima: '
        'contatta il nutrizionista.',
      );
    }
    _passatoPrenotazione(nuovoInizio);
    _verificaFinestra(v.pazienteId, nuovoInizio);
    _verificaSlot(nuovoInizio);
    final nuova = v.copiaCon(
      inizio: nuovoInizio,
      durataMin: _disponibilita.durataMin,
    );
    if (_occupato(nuova.intervallo, tranne: v.id)) {
      throw _errore('CN003', 'Lo slot non è più disponibile: scegline un altro.');
    }
    _sostituisci(nuova);
    _avvisa(
      Ruolo.nutrizionista,
      TipoNotifica.visitaSpostata,
      'Un paziente ha spostato la visita: ${testoQuandoVisita(nuovoInizio)}',
      nuova,
    );
    notifyListeners();
  }

  @override
  Future<int> avvisiFinestra() async {
    await _rete();
    final id = mioPazienteId();
    final f = _finestre[id];
    if (f == null ||
        statoFinestra(f, adesso()) != StatoFinestra.aperta ||
        _haVisitaFutura(id)) {
      return 0;
    }
    final gia = notifiche
        .tutte(Ruolo.paziente)
        .any(
          (n) =>
              n.tipo == TipoNotifica.finestraPrenotazione &&
              n.riferimento['dal'] == f.dal,
        );
    if (gia) return 0;
    notifiche.aggiungi(
      Ruolo.paziente,
      TipoNotifica.finestraPrenotazione,
      'Puoi prenotare la tua prossima visita',
      riferimento: {'paziente_id': id, 'dal': f.dal},
    );
    return 1;
  }
}
