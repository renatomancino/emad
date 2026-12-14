import '../../domain/modelli/notifica.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/profilo.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../../domain/regole/notifiche.dart';
import '../../domain/repository/notifiche_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../../domain/repository/promemoria_locali.dart';
import 'check_in_repository_finto.dart';
import 'pazienti_repository_finto.dart';

/// Notifiche in memoria (test e `CENATO_RUOLO_FINTO`), con le stesse regole
/// della migrazione 014. Ogni notifica ha un destinatario (ruolo): nella
/// demo finta c'è un solo utente alla volta.
class NotificheRepositoryFinto extends NotificheRepository {
  NotificheRepositoryFinto({
    required this.ruolo,
    this.dati,
    this.checkIn,
    DateTime Function()? adesso,
  }) : adesso = adesso ?? DateTime.now;

  /// Ruolo dell'utente collegato (`null` = nessuno).
  final Ruolo? Function() ruolo;
  final DatiFinti? dati;
  final CheckInRepositoryFinto? checkIn;
  DateTime Function() adesso;

  bool nonRaggiungibile = false;

  final List<(Ruolo, Notifica)> _righe = [];
  PreferenzeNotifiche _preferenze = const PreferenzeNotifiche();
  final Map<String, DateTime> visite = {};
  int _contatore = 0;

  void _controlla() {
    if (nonRaggiungibile) {
      throw const ErroreOperazione(
        'Connessione non riuscita. Controlla la rete e riprova.',
        codice: 'rete',
      );
    }
  }

  /// Aggiunge una notifica per [per] (come i trigger del database).
  Notifica aggiungi(
    Ruolo per,
    TipoNotifica tipo,
    String titolo, {
    Map<String, dynamic> riferimento = const {},
    DateTime? orario,
  }) {
    final n = Notifica(
      id: 'n-${++_contatore}',
      tipo: tipo,
      titolo: titolo,
      riferimento: riferimento,
      orario: orario ?? adesso(),
    );
    _righe.add((per, n));
    notifyListeners();
    return n;
  }

  /// Tutte le notifiche di un ruolo (per i test e per l'agenda finta).
  List<Notifica> tutte(Ruolo per) => [
    for (final (r, n) in _righe)
      if (r == per) n,
  ];

  Iterable<Notifica> get _mie {
    final r = ruolo();
    return [
      for (final (per, n) in _righe)
        if (per == r) n,
    ];
  }

  void _sostituisci(String id, Notifica Function(Notifica) f) {
    final i = _righe.indexWhere((e) => e.$2.id == id);
    if (i >= 0) _righe[i] = (_righe[i].$1, f(_righe[i].$2));
  }

  @override
  Future<List<Notifica>> elenco({int limite = 50}) async {
    _controlla();
    return (_mie.toList()..sort((a, b) => b.orario.compareTo(a.orario)))
        .take(limite)
        .toList();
  }

  @override
  Future<int> nonLette() async {
    _controlla();
    return _mie.where((n) => n.nonLetta).length;
  }

  @override
  Future<void> segnaLetta(String id) async {
    _controlla();
    _sostituisci(id, (n) => n.nonLetta ? n.copiaCon(lettaIl: adesso()) : n);
    notifyListeners();
  }

  @override
  Future<void> segnaTutteLette() async {
    _controlla();
    for (final n in _mie.toList()) {
      if (n.nonLetta) _sostituisci(n.id, (n) => n.copiaCon(lettaIl: adesso()));
    }
    notifyListeners();
  }

  @override
  Future<List<Notifica>> daConsegnare() async {
    _controlla();
    return [
      for (final n in _mie)
        if (!n.consegnata &&
            n.nonLetta &&
            n.tipo != TipoNotifica.promemoriaPasto)
          n,
    ];
  }

  @override
  Future<void> segnaConsegnate(Iterable<String> ids) async {
    _controlla();
    for (final id in ids) {
      _sostituisci(id, (n) => n.copiaCon(consegnata: true));
    }
  }

  @override
  Future<PreferenzeNotifiche> preferenze() async {
    _controlla();
    return _preferenze;
  }

  @override
  Future<void> salvaPreferenze(PreferenzeNotifiche p) async {
    _controlla();
    _preferenze = p;
    notifyListeners();
  }

  @override
  Future<DateTime?> prossimaVisita(String pazienteId) async {
    _controlla();
    final v = visite[pazienteId];
    return v != null && v.isAfter(adesso()) ? v : null;
  }

  /// Come `genera_avvisi_inattivita()`: un avviso per paziente attivo senza
  /// check-in da [giorniSenzaCheckInAvviso] giorni, una volta per periodo.
  @override
  Future<int> aggiornaAvvisiInattivita() async {
    _controlla();
    if (ruolo() != Ruolo.nutrizionista) return 0;
    var nuovi = 0;
    final oggi = soloData(adesso());
    for (final p in dati?.pazienti ?? const <PazienteElenco>[]) {
      if (p.stato != StatoPaziente.attivo) continue;
      final date = [
        for (final c in checkIn?.righeDi(p.id) ?? const []) soloData(c.data),
      ]..sort();
      final riferimento = date.isNotEmpty
          ? date.last
          : (p.dataCollegamento == null ? null : soloData(p.dataCollegamento!));
      if (!daAvvisareInattivita(riferimento, oggi)) continue;
      final gia = _righe.any(
        (e) =>
            e.$1 == Ruolo.nutrizionista &&
            e.$2.tipo == TipoNotifica.inattivita &&
            e.$2.riferimento['paziente_id'] == p.id &&
            !(e.$2.riferimento['dal'] as DateTime).isBefore(riferimento!),
      );
      if (gia) continue;
      aggiungi(
        Ruolo.nutrizionista,
        TipoNotifica.inattivita,
        'Un paziente non fa check-in da $giorniSenzaCheckInAvviso giorni o più',
        riferimento: {'paziente_id': p.id, 'dal': riferimento},
      );
      nuovi++;
    }
    return nuovi;
  }
}

/// Notifiche locali finte: registrano cosa sarebbe stato programmato.
class PromemoriaLocaliFinti implements PromemoriaLocali {
  PermessoNotifiche stato = PermessoNotifiche.concesso;

  /// Risposta alla richiesta del permesso.
  PermessoNotifiche rispostaRichiesta = PermessoNotifiche.concesso;

  final Map<int, PromemoriaLocale> programmati = {};
  final List<PromemoriaLocale> mostrate = [];
  int richiestePermesso = 0;
  int impostazioniAperte = 0;

  @override
  Future<void> inizializza() async {}

  @override
  Future<PermessoNotifiche> permesso() async => stato;

  @override
  Future<PermessoNotifiche> chiediPermesso() async {
    richiestePermesso++;
    return stato = rispostaRichiesta;
  }

  @override
  Future<void> apriImpostazioni() async => impostazioniAperte++;

  @override
  Future<void> programma(
    List<PromemoriaLocale> promemoria, {
    required Iterable<int> idDaSostituire,
  }) async {
    for (final id in idDaSostituire) {
      programmati.remove(id);
    }
    // Come Android: senza permesso le notifiche non compaiono, ma
    // programmarle non è un errore.
    for (final p in promemoria) {
      programmati[p.id] = p;
    }
  }

  @override
  Future<void> mostra(PromemoriaLocale notifica) async =>
      mostrate.add(notifica);

  @override
  Future<void> annullaTutti() async => programmati.clear();
}
