import '../modelli/misura_peso.dart';
import '../modelli/storico.dart';
import 'aderenza.dart';
import 'check_in.dart' show soloData;

/// Calcoli della sezione Andamento (UC_GM_1, UC_GM_2, RF_GM_1, RF_GM_2,
/// RF_GM_4): funzioni pure, testate in `test/andamento_test.dart`.
/// L'aderenza passa **sempre** da `aderenza.dart` (nessuna seconda formula).

/// Intervallo di peso accettato dall'app, in kg (scheda: "es. 20-300"; il
/// database accetta 20-400). [DA CONFERMARE]
const double pesoMinimoKg = 20;
const double pesoMassimoKg = 300;

/// Controlla il peso scritto dall'utente (accetta la virgola, un decimale);
/// restituisce il messaggio o `null`.
String? validaPeso(String testo) {
  final t = testo.trim().replaceAll(',', '.');
  if (t.isEmpty) return 'Scrivi il peso in kg.';
  final n = double.tryParse(t);
  if (n == null || n.isNaN || n.isInfinite) {
    return 'Scrivi un numero, per esempio 72,5.';
  }
  if (n < pesoMinimoKg || n > pesoMassimoKg) {
    return 'Il peso deve essere tra ${pesoMinimoKg.toInt()} e '
        '${pesoMassimoKg.toInt()} kg.';
  }
  if ((n * 10 - (n * 10).roundToDouble()).abs() > 1e-9) {
    return 'Usa al massimo un decimale.';
  }
  return null;
}

/// Peso già validato da [validaPeso].
double leggiPeso(String testo) =>
    double.parse(testo.trim().replaceAll(',', '.'));

/// Peso attuale e variazione dalla prima misura (RF_GM_4).
class VariazionePeso {
  const VariazionePeso({required this.attuale, required this.iniziale});

  final MisuraPeso attuale;
  final MisuraPeso iniziale;

  /// kg in più (positivo) o in meno (negativo) dall'inizio, un decimale.
  double get differenzaKg =>
      ((attuale.valoreKg - iniziale.valoreKg) * 10).roundToDouble() / 10;

  /// `true` con una sola misura: non c'è ancora una variazione.
  bool get sola => attuale.data == iniziale.data;
}

/// `null` senza misure. Le misure possono arrivare in qualunque ordine.
VariazionePeso? variazionePeso(List<MisuraPeso> misure) {
  if (misure.isEmpty) return null;
  final ordinate = [...misure]..sort((a, b) => a.data.compareTo(b.data));
  return VariazionePeso(attuale: ordinate.last, iniziale: ordinate.first);
}

/// Indice di aderenza di ogni giorno tra [dal] e [al] compresi.
///
/// - Giorno con check-in: l'indice del giorno dello storico (stessa funzione
///   `aderenzaGiorno`, sui pasti previsti della versione del piano usata).
/// - Giorno del percorso senza nessun check-in: i pasti previsti oggi dal
///   piano per quel giorno della settimana, con nessun check-in, cioè 0.
/// - Prima di [inizioPiano] (senza check-in) o senza pasti previsti:
///   nessun indice (`null`).
Map<DateTime, double?> indiciGiornalieri({
  required List<GiornoStorico> giorni,
  required DateTime dal,
  required DateTime al,
  required DateTime? inizioPiano,
  required List<String> Function(int giornoSettimana) pastiPrevisti,
}) {
  final perData = {for (final g in giorni) soloData(g.data): g};
  final risultato = <DateTime, double?>{};
  final inizio = inizioPiano == null ? null : soloData(inizioPiano);
  for (
    var d = soloData(dal);
    !d.isAfter(soloData(al));
    d = DateTime(d.year, d.month, d.day + 1)
  ) {
    final g = perData[d];
    if (g != null && g.pastiPrevisti.isNotEmpty) {
      // I check-in dicono già quale piano valeva quel giorno.
      risultato[d] = g.aderenza;
    } else if (inizio == null || d.isBefore(inizio)) {
      risultato[d] = null;
    } else {
      risultato[d] = aderenzaGiorno(pastiPrevisti(d.weekday), const []);
    }
  }
  return risultato;
}

/// Andamento dell'aderenza tra due settimane.
enum Tendenza { meglio, peggio, stabile }

/// Aderenza dell'ultima settimana rispetto alla precedente (RF_GM_4).
class ConfrontoAderenza {
  const ConfrontoAderenza({required this.ultima, required this.precedente});

  /// Media dei 7 giorni fino a ieri (oggi è ancora in corso) e dei 7 prima;
  /// `null` se la settimana non ha giorni con un indice.
  final double? ultima;
  final double? precedente;

  /// Differenza in punti percentuali (es. +6), `null` se manca una delle due.
  int? get differenzaPunti => ultima == null || precedente == null
      ? null
      : ((ultima! - precedente!) * 100).round();

  /// Stabile entro 2 punti percentuali. [DA CONFERMARE]
  Tendenza? get tendenza {
    final d = differenzaPunti;
    if (d == null) return null;
    if (d.abs() <= 2) return Tendenza.stabile;
    return d > 0 ? Tendenza.meglio : Tendenza.peggio;
  }
}

/// Confronto tra le ultime due settimane complete fino a ieri rispetto a
/// [oggi], dagli [indici] giornalieri (con `mediaAderenza`).
ConfrontoAderenza confrontoSettimane(
  Map<DateTime, double?> indici,
  DateTime oggi,
) {
  final ieri = soloData(oggi).subtract(const Duration(days: 1));
  Iterable<double?> settimana(int fineGiorniFa) => [
    for (var i = 0; i < 7; i++)
      indici[DateTime(ieri.year, ieri.month, ieri.day - fineGiorniFa - i)],
  ];
  return ConfrontoAderenza(
    ultima: mediaAderenza(settimana(0)),
    precedente: mediaAderenza(settimana(7)),
  );
}

/// Media settimanale per il grafico: blocchi di 7 giorni che finiscono a
/// [al], dal più vecchio; i blocchi senza indice restano `null`.
List<({DateTime inizio, double? media})> aderenzaSettimanale(
  Map<DateTime, double?> indici, {
  required DateTime dal,
  required DateTime al,
}) {
  final fine = soloData(al);
  final inizio = soloData(dal);
  final blocchi = <({DateTime inizio, double? media})>[];
  var f = fine;
  while (!f.isBefore(inizio)) {
    final i = DateTime(f.year, f.month, f.day - 6);
    final valori = [
      for (var k = 0; k < 7; k++) indici[DateTime(f.year, f.month, f.day - k)],
    ];
    blocchi.add((
      inizio: i.isBefore(inizio) ? inizio : i,
      media: mediaAderenza(valori),
    ));
    f = DateTime(f.year, f.month, f.day - 7);
  }
  return blocchi.reversed.toList();
}

/// Giorni con almeno un check-in negli [giorni] dello storico: sotto i 7 la
/// sezione mostra un messaggio invece di un confronto poco significativo.
int giorniConCheckIn(List<GiornoStorico> giorni) =>
    giorni.where((g) => g.voci.isNotEmpty).length;
