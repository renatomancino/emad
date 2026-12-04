import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/regole/check_in.dart';
import '../../domain/repository/check_in_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;

/// Check-in in memoria, senza Supabase (test e `CENATO_RUOLO_FINTO`).
/// Applica le stesse regole del database: una riga per paziente, pasto e
/// data, e correzione solo entro [giorniCorrezioneCheckIn].
class CheckInRepositoryFinto extends CheckInRepository {
  CheckInRepositoryFinto({DateTime Function()? adesso})
    : adesso = adesso ?? DateTime.now;

  /// Orologio usato per la finestra di correzione; i test lo fissano.
  DateTime Function() adesso;

  /// Righe salvate, per chiave "paziente|pasto|data".
  final Map<String, CheckIn> _righe = {};

  /// Paziente di ogni riga (la chiave lo contiene, ma così è più leggibile).
  final Map<String, String> _pazienteDi = {};

  /// Con `true` ogni operazione fallisce come un errore di rete (test).
  bool nonRaggiungibile = false;

  /// Con `true` il **primo** invio di ogni pasto e giorno fallisce come un
  /// errore di rete e il successivo riesce: serve a vedere "Riprova"
  /// sull'emulatore (`--dart-define=CENATO_RETE_FINTA=instabile`).
  bool instabile = false;
  final Set<String> _giaFallito = {};

  /// Numero di salvataggi riusciti (i test controllano che non si invii due
  /// volte).
  int salvataggi = 0;

  /// Attesa simulata del server in [registra] (test del "salvataggio in
  /// corso", senza doppio invio).
  Duration ritardo = Duration.zero;

  int _contatore = 0;

  /// Pasti extra, per paziente (dal più vecchio).
  final Map<String, List<PastoExtra>> _extra = {};

  static String _chiave(String pazienteId, String pastoId, DateTime data) {
    final d = soloData(data);
    return '$pazienteId|$pastoId|${d.year}-${d.month}-${d.day}';
  }

  static const _erroreRete = ErroreOperazione(
    'Connessione non riuscita. Controlla la rete e riprova.',
    codice: 'rete',
  );

  void _controlla() {
    if (nonRaggiungibile) throw _erroreRete;
  }

  /// Carica righe già "salvate" senza passare dalle regole (dati di prova del
  /// passato, oltre la finestra di correzione).
  void precarica(String pazienteId, Iterable<CheckIn> righe) {
    for (final c in righe) {
      final k = _chiave(pazienteId, c.pastoId, c.data);
      _righe[k] = c.copyWith(id: c.id ?? 'ci-${++_contatore}');
      _pazienteDi[k] = pazienteId;
    }
  }

  /// Tutte le righe di un paziente (per i test e per lo storico).
  List<CheckIn> righeDi(String pazienteId) => [
    for (final e in _righe.entries)
      if (_pazienteDi[e.key] == pazienteId) e.value,
  ];

  @override
  Future<List<CheckIn>> delGiorno(String pazienteId, DateTime data) async {
    _controlla();
    final giorno = soloData(data);
    return [
      for (final c in righeDi(pazienteId))
        if (soloData(c.data) == giorno) c,
    ];
  }

  @override
  Future<CheckIn> registra(String pazienteId, CheckIn checkIn) async {
    if (ritardo > Duration.zero) await Future<void>.delayed(ritardo);
    _controlla();
    final k = _chiave(pazienteId, checkIn.pastoId, checkIn.data);
    if (instabile && _giaFallito.add(k)) throw _erroreRete;
    // Come le policy RLS: solo oggi o il giorno prima.
    if (!checkInModificabile(checkIn.data, adesso())) {
      throw const ErroreOperazione(
        messaggioCorrezioneScaduta,
        codice: 'correzione_scaduta',
      );
    }
    final problema = validaCheckIn(checkIn);
    if (problema != null) throw ErroreOperazione(problema, codice: 'db');
    // Upsert: la riga esistente tiene il suo id (correzione, non doppione).
    final esistente = _righe[k];
    final salvato = CheckIn(
      id: esistente?.id ?? 'ci-${++_contatore}',
      pastoId: checkIn.pastoId,
      data: soloData(checkIn.data),
      stato: checkIn.stato,
      alternativaId: checkIn.alternativaId,
      etichetta: checkIn.etichetta,
      nota: checkIn.nota,
      aggiornatoIl: adesso(),
    );
    _righe[k] = salvato;
    _pazienteDi[k] = pazienteId;
    salvataggi++;
    notifyListeners();
    return salvato;
  }

  /// Pasti extra di un paziente (test e storico).
  List<PastoExtra> extraDi(String pazienteId) => [...?_extra[pazienteId]];

  /// Carica pasti extra di prova senza passare dalle regole.
  void precaricaExtra(String pazienteId, Iterable<PastoExtra> righe) {
    final lista = _extra[pazienteId] ??= [];
    for (final e in righe) {
      lista.add(
        PastoExtra(
          id: e.id ?? 'pe-${++_contatore}',
          data: soloData(e.data),
          tipo: e.tipo,
          etichetta: e.etichetta,
          nota: e.nota,
          creatoIl: e.creatoIl ?? e.data,
        ),
      );
    }
  }

  @override
  Future<List<PastoExtra>> extraDelGiorno(
    String pazienteId,
    DateTime data,
  ) async {
    _controlla();
    final giorno = soloData(data);
    return [
      for (final e in extraDi(pazienteId))
        if (e.data == giorno) e,
    ];
  }

  @override
  Future<PastoExtra> registraExtra(String pazienteId, PastoExtra extra) async {
    if (ritardo > Duration.zero) await Future<void>.delayed(ritardo);
    _controlla();
    // Con la rete instabile fallisce il primo pasto extra di ogni giorno.
    final k = 'extra|$pazienteId|${soloData(extra.data)}';
    if (instabile && _giaFallito.add(k)) throw _erroreRete;
    if (!checkInModificabile(extra.data, adesso())) {
      throw const ErroreOperazione(
        'Un pasto extra si segnala solo per oggi o per ieri.',
        codice: 'correzione_scaduta',
      );
    }
    final problema = validaPastoExtra(
      etichetta: extra.etichetta,
      nota: extra.nota,
    );
    if (problema != null) throw ErroreOperazione(problema, codice: 'db');
    final salvato = PastoExtra(
      id: 'pe-${++_contatore}',
      data: soloData(extra.data),
      tipo: extra.tipo,
      etichetta: extra.etichetta,
      nota: extra.nota,
      creatoIl: adesso(),
    );
    (_extra[pazienteId] ??= []).add(salvato);
    salvataggi++;
    notifyListeners();
    return salvato;
  }
}
