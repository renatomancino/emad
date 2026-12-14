/// Modelli dell'agenda (RAD §3.4.3: Appuntamento, Disponibilita, Slot;
/// UC_GV_1-UC_GV_4, SCD_2). Tutti gli istanti sono assoluti (`DateTime`);
/// quando servono giorno e ora si convertono in Europe/Rome con
/// `lib/domain/regole/fuso_agenda.dart`.
library;

/// Stati di una visita (SCD_2, enum `stato_visita`).
enum StatoVisita {
  fissata('fissata', 'Fissata'),
  prenotata('prenotata', 'Prenotata'),
  annullata('annullata', 'Annullata'),
  svolta('svolta', 'Svolta');

  const StatoVisita(this.valoreDb, this.etichetta);

  final String valoreDb;
  final String etichetta;

  static StatoVisita daDb(String? v) => values.firstWhere(
    (s) => s.valoreDb == v,
    orElse: () => StatoVisita.fissata,
  );

  /// Visita ancora valida (occupa lo slot, conta come "visita futura" se
  /// non è passata).
  bool get attiva => this == fissata || this == prenotata;
}

/// Chi ha creato la visita (enum `origine_visita`).
enum OrigineVisita {
  nutrizionista('nutrizionista'),
  paziente('paziente');

  const OrigineVisita(this.valoreDb);

  final String valoreDb;

  static OrigineVisita daDb(String? v) => values.firstWhere(
    (o) => o.valoreDb == v,
    orElse: () => OrigineVisita.nutrizionista,
  );
}

/// Un intervallo di tempo occupato o libero.
class Intervallo {
  const Intervallo(this.inizio, this.fine);

  final DateTime inizio;
  final DateTime fine;

  /// `true` se i due intervalli si sovrappongono almeno in parte (gli
  /// estremi che si toccano non contano: 14:00-14:45 e 14:45-15:30 sono
  /// slot contigui, non in conflitto).
  bool sovrapposto(Intervallo altro) =>
      inizio.isBefore(altro.fine) && altro.inizio.isBefore(fine);

  @override
  bool operator ==(Object other) =>
      other is Intervallo &&
      other.inizio.isAtSameMomentAs(inizio) &&
      other.fine.isAtSameMomentAs(fine);

  @override
  int get hashCode =>
      Object.hash(inizio.millisecondsSinceEpoch, fine.millisecondsSinceEpoch);

  @override
  String toString() => 'Intervallo($inizio - $fine)';
}

/// Uno slot libero prenotabile (Entity Slot).
typedef Slot = Intervallo;

/// Entity Appuntamento: una visita tra nutrizionista e paziente.
class Visita {
  const Visita({
    required this.id,
    required this.pazienteId,
    required this.inizio,
    required this.durataMin,
    required this.stato,
    required this.origine,
    this.nota,
  });

  final String id;
  final String pazienteId;
  final DateTime inizio;
  final int durataMin;
  final StatoVisita stato;
  final OrigineVisita origine;
  final String? nota;

  DateTime get fine => inizio.add(Duration(minutes: durataMin));

  Intervallo get intervallo => Intervallo(inizio, fine);

  bool get attiva => stato.attiva;

  /// Visita attiva non ancora terminata: "visita futura" di SCD_2/RF_GV_8.
  bool futura(DateTime adesso) => attiva && fine.isAfter(adesso);

  Visita copiaCon({
    DateTime? inizio,
    int? durataMin,
    StatoVisita? stato,
    String? nota,
  }) => Visita(
    id: id,
    pazienteId: pazienteId,
    inizio: inizio ?? this.inizio,
    durataMin: durataMin ?? this.durataMin,
    stato: stato ?? this.stato,
    origine: origine,
    nota: nota ?? this.nota,
  );

  @override
  String toString() => 'Visita($id, $inizio, ${stato.valoreDb})';
}

/// Una fascia oraria di ricevimento in un giorno della settimana (Entity
/// Disponibilita, RF_GV_6). Gli orari sono locali (Europe/Rome), in minuti
/// dalla mezzanotte.
class FasciaOraria {
  const FasciaOraria({
    required this.giorno,
    required this.inizioMin,
    required this.fineMin,
  });

  /// 1 = lunedì ... 7 = domenica (come `DateTime.weekday`).
  final int giorno;
  final int inizioMin;
  final int fineMin;

  static String _hhmm(int minuti) =>
      '${(minuti ~/ 60).toString().padLeft(2, '0')}:'
      '${(minuti % 60).toString().padLeft(2, '0')}';

  String get inizioTesto => _hhmm(inizioMin);
  String get fineTesto => _hhmm(fineMin);

  FasciaOraria copiaCon({int? giorno, int? inizioMin, int? fineMin}) =>
      FasciaOraria(
        giorno: giorno ?? this.giorno,
        inizioMin: inizioMin ?? this.inizioMin,
        fineMin: fineMin ?? this.fineMin,
      );

  @override
  bool operator ==(Object other) =>
      other is FasciaOraria &&
      other.giorno == giorno &&
      other.inizioMin == inizioMin &&
      other.fineMin == fineMin;

  @override
  int get hashCode => Object.hash(giorno, inizioMin, fineMin);

  @override
  String toString() => 'Fascia($giorno $inizioTesto-$fineTesto)';
}

/// Disponibilità settimanale del nutrizionista e durata della visita
/// (RF_GV_6, UC_GV_3).
class DisponibilitaSettimanale {
  const DisponibilitaSettimanale({
    this.durataMin = durataVisitaPredefinita,
    this.fasce = const [],
  });

  /// Durata predefinita della visita (stesso valore della colonna
  /// `nutrizionisti.durata_visita_min`).
  static const durataVisitaPredefinita = 45;

  final int durataMin;
  final List<FasciaOraria> fasce;

  bool get vuota => fasce.isEmpty;

  List<FasciaOraria> delGiorno(int giorno) =>
      [
        for (final f in fasce)
          if (f.giorno == giorno) f,
      ]..sort((a, b) => a.inizioMin.compareTo(b.inizioMin));

  DisponibilitaSettimanale copiaCon({
    int? durataMin,
    List<FasciaOraria>? fasce,
  }) => DisponibilitaSettimanale(
    durataMin: durataMin ?? this.durataMin,
    fasce: fasce ?? this.fasce,
  );
}

/// Periodo in cui un paziente può prenotare la prossima visita (RF_GV_7).
/// Sono date di calendario (ora di Roma): [dal] e [al] sono inclusi.
class FinestraPrenotazione {
  const FinestraPrenotazione({required this.dal, required this.al});

  final DateTime dal;
  final DateTime al;

  /// Normalizza a data senza ora.
  factory FinestraPrenotazione.date(DateTime dal, DateTime al) =>
      FinestraPrenotazione(
        dal: DateTime(dal.year, dal.month, dal.day),
        al: DateTime(al.year, al.month, al.day),
      );

  @override
  bool operator ==(Object other) =>
      other is FinestraPrenotazione && other.dal == dal && other.al == al;

  @override
  int get hashCode => Object.hash(dal, al);

  @override
  String toString() => 'Finestra($dal - $al)';
}
