import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/modelli/piano_alimentare.dart';
import 'piani_repository_finto.dart';
import '../../domain/regole/check_in.dart';
import '../../domain/repository/check_in_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;

/// Check-in in memoria, senza Supabase (test e `CENATO_RUOLO_FINTO`).
/// Applica le stesse regole del database: una riga per paziente, pasto e
/// data, e correzione solo entro [giorniCorrezioneCheckIn].
class CheckInRepositoryFinto extends CheckInRepository {
  CheckInRepositoryFinto({DateTime Function()? adesso, this.piani})
    : adesso = adesso ?? DateTime.now;

  /// Piani finti, per sapere tipo e giorno dei pasti nello storico.
  PianiRepositoryFinto? piani;

  /// Commenti del nutrizionista, per id del check-in.
  final Map<String, List<CommentoCheckIn>> _commenti = {};

  /// Aggiunge un commento del nutrizionista a un check-in (dati di prova,
  /// test e `CommentiRepositoryFinto`).
  CommentoCheckIn commenta(String checkInId, String testo, {DateTime? il}) {
    final c = CommentoCheckIn(
      id: 'cm-${++_contatore}',
      testo: testo,
      creatoIl: il ?? adesso(),
    );
    (_commenti[checkInId] ??= []).add(c);
    return c;
  }

  /// Il commento [commentoId] e il check-in a cui appartiene.
  ({String checkInId, CommentoCheckIn commento})? commento(String commentoId) {
    for (final e in _commenti.entries) {
      for (final c in e.value) {
        if (c.id == commentoId) return (checkInId: e.key, commento: c);
      }
    }
    return null;
  }

  /// Sostituisce il testo di un commento (stessa data).
  CommentoCheckIn sostituisciCommento(String commentoId, String testo) {
    final trovato = commento(commentoId)!;
    final lista = _commenti[trovato.checkInId]!;
    final nuovo = CommentoCheckIn(
      id: commentoId,
      testo: testo,
      creatoIl: trovato.commento.creatoIl,
    );
    lista[lista.indexOf(trovato.commento)] = nuovo;
    return nuovo;
  }

  /// Segna letti i commenti dei check-in del paziente (UC_GC_2); restituisce
  /// quanti erano nuovi.
  int segnaCommentiLetti(String pazienteId, DateTime il) {
    var n = 0;
    for (final c in righeDi(pazienteId)) {
      final lista = _commenti[c.id];
      if (lista == null) continue;
      for (var i = 0; i < lista.length; i++) {
        if (lista[i].nonLetto) {
          lista[i] = lista[i].conLettoIl(il);
          n++;
        }
      }
    }
    return n;
  }

  /// Commenti non letti dei check-in del paziente.
  int commentiNonLetti(String pazienteId) =>
      [for (final c in righeDi(pazienteId)) ...?_commenti[c.id]]
          .where((m) => m.nonLetto)
          .length;

  /// `true` se il check-in esiste (per il commento finto).
  bool esisteCheckIn(String checkInId) =>
      _righe.values.any((c) => c.id == checkInId);

  /// Paziente del check-in [checkInId].
  String? pazienteDelCheckIn(String checkInId) {
    for (final e in _righe.entries) {
      if (e.value.id == checkInId) return _pazienteDi[e.key];
    }
    return null;
  }

  /// Avvisa chi legge storico e commenti (dopo un commento finto).
  void avvisa() => notifyListeners();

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

  @override
  Future<PaginaStorico> storico(String pazienteId, {required DateTime al}) =>
      _periodo(
        pazienteId,
        soloData(
          al,
        ).subtract(const Duration(days: CheckInRepository.giorniPerPagina - 1)),
        soloData(al),
      );

  @override
  Future<List<GiornoStorico>> giorni(
    String pazienteId, {
    required DateTime dal,
    required DateTime al,
  }) async => (await _periodo(pazienteId, soloData(dal), soloData(al))).giorni;

  /// Giorni con dati tra [inizio] e [fine] compresi.
  Future<PaginaStorico> _periodo(
    String pazienteId,
    DateTime inizio,
    DateTime fine,
  ) async {
    if (ritardo > Duration.zero) await Future<void>.delayed(ritardo);
    _controlla();
    bool nelPeriodo(DateTime d) =>
        !soloData(d).isBefore(inizio) && !soloData(d).isAfter(fine);
    final checkIn = righeDi(pazienteId).where((c) => nelPeriodo(c.data));
    final extra = extraDi(pazienteId).where((e) => nelPeriodo(e.data));
    final date = {
      for (final c in checkIn) soloData(c.data),
      for (final e in extra) e.data,
    }.toList()..sort((a, b) => b.compareTo(a));
    final giorni = <GiornoStorico>[];
    for (final d in date) {
      final voci = <VoceStorico>[];
      final previsti = <String>{};
      for (final c in checkIn.where((c) => soloData(c.data) == d)) {
        final trovato = piani?.pastoConGiorno(c.pastoId);
        if (trovato != null) {
          previsti.addAll(trovato.giorno.pasti.map((p) => p.chiave));
        }
        AlternativaPiano? alternativa;
        for (final v in trovato?.pasto.voci ?? const <VocePiano>[]) {
          for (final a in v.alternative) {
            if (a.id != null && a.id == c.alternativaId) alternativa = a;
          }
        }
        voci.add(
          VoceStorico(
            checkIn: c,
            tipo: trovato?.pasto.tipo ?? TipoPasto.spuntino,
            orario: trovato?.pasto.orario,
            alternativaNome: alternativa?.alimento.nome,
            alternativaQuantitaG: alternativa?.quantitaG,
            commenti: [...?_commenti[c.id]],
          ),
        );
      }
      voci.sort((a, b) => a.tipo.index.compareTo(b.tipo.index));
      giorni.add(
        GiornoStorico(
          data: d,
          voci: voci,
          pastiPrevisti: previsti.toList(),
          extra: [
            for (final e in extra)
              if (e.data == d) e,
          ],
        ),
      );
    }
    final altri =
        righeDi(pazienteId).any((c) => soloData(c.data).isBefore(inizio)) ||
        extraDi(pazienteId).any((e) => e.data.isBefore(inizio));
    return PaginaStorico(giorni: giorni, dal: inizio, al: fine, altri: altri);
  }

  @override
  Future<List<CommentoRecente>> ultimiCommenti(
    String pazienteId, {
    int? limite = 3,
  }) async {
    _controlla();
    final tutti = <CommentoRecente>[
      for (final c in righeDi(pazienteId))
        for (final m in _commenti[c.id] ?? const <CommentoCheckIn>[])
          CommentoRecente(
            id: m.id,
            lettoIl: m.lettoIl,
            testo: m.testo,
            creatoIl: m.creatoIl,
            dataPasto: soloData(c.data),
            tipo: piani?.pastoConGiorno(c.pastoId)?.pasto.tipo,
          ),
    ]..sort((a, b) => b.creatoIl.compareTo(a.creatoIl));
    return limite == null ? tutti : tutti.take(limite).toList();
  }
}
