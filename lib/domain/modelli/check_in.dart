/// Check-in di un pasto previsto (UC_GD_1, RF_GD_1, entity CheckIn).
///
/// Il paziente segna ogni pasto del piano con uno di quattro stati; i punti
/// di ogni stato stanno **solo qui** (CLAUDE.md, regola 1) e li usa il
/// calcolo dell'aderenza (`regole/aderenza.dart`).
enum StatoCheckIn {
  seguito('seguito', 'Seguito', 1),
  alternativa('alternativa', 'Alternativa', 1),
  fuoriPiano('fuori_piano', 'Fuori piano', 0.5),
  saltato('saltato', 'Saltato', 0);

  const StatoCheckIn(this.valoreDb, this.etichetta, this.punti);

  /// Valore dell'enum `stato_checkin` nel database.
  final String valoreDb;

  /// Testo mostrato all'utente.
  final String etichetta;

  /// Punti dell'indice di aderenza (Seguito 1, Alternativa 1, Fuori piano
  /// 0,5, Saltato 0). Un pasto senza check-in vale 0.
  final double punti;

  static StatoCheckIn daDb(String? valore) => values.firstWhere(
    (s) => s.valoreDb == valore,
    orElse: () =>
        throw FormatException('Stato del check-in sconosciuto: $valore'),
  );
}

/// Un check-in registrato (o da registrare) per un pasto in una data.
///
/// Nel database c'è **una sola riga** per paziente, pasto e data (vincolo
/// `unique`): un secondo check-in dello stesso pasto è una correzione.
class CheckIn {
  const CheckIn({
    this.id,
    required this.pastoId,
    required this.data,
    required this.stato,
    this.alternativaId,
    this.etichetta,
    this.nota,
    this.aggiornatoIl,
  });

  /// `null` finché il server non ha confermato il salvataggio.
  final String? id;

  /// Id del pasto previsto (`pasti.id`, `PastoPiano.chiave`).
  final String pastoId;

  /// Giorno del pasto (solo la data, ora a mezzanotte).
  final DateTime data;
  final StatoCheckIn stato;

  /// Solo con [StatoCheckIn.alternativa]: l'alternativa scelta tra quelle
  /// previste dal nutrizionista (RF_GD_2, niente testo libero).
  final String? alternativaId;

  /// Solo con [StatoCheckIn.fuoriPiano]: etichetta rapida (RF_GD_7).
  final String? etichetta;

  /// Nota breve facoltativa.
  final String? nota;

  /// Ultima modifica confermata dal server.
  final DateTime? aggiornatoIl;

  /// `true` se il server lo ha già salvato.
  bool get registrato => id != null;

  /// Stessa scelta (stato, alternativa, etichetta, nota): serve a non
  /// reinviare una correzione che non cambia nulla.
  bool stessaScelta(CheckIn altro) =>
      stato == altro.stato &&
      alternativaId == altro.alternativaId &&
      etichetta == altro.etichetta &&
      nota == altro.nota;

  CheckIn copyWith({String? id, DateTime? aggiornatoIl}) => CheckIn(
    id: id ?? this.id,
    pastoId: pastoId,
    data: data,
    stato: stato,
    alternativaId: alternativaId,
    etichetta: etichetta,
    nota: nota,
    aggiornatoIl: aggiornatoIl ?? this.aggiornatoIl,
  );
}
