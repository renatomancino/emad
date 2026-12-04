import '../modelli/check_in.dart';
import '../modelli/piano_alimentare.dart';
import '../modelli/storico.dart';
import 'check_in.dart' show soloData;
import 'soglie.dart';

/// Aderenza per tipo di pasto e giorno della settimana (UC_GM_3, SC_GM_3,
/// RF_GM_5): quali pasti il paziente salta o sostituisce di più.
///
/// - Contano i **check-in registrati** del periodo, raggruppati per tipo di
///   pasto (non per voce del piano: un cambio di versione non spezza i dati).
/// - Punteggio di una cella = media dei punti dei suoi check-in, con la
///   stessa tabella di tutta l'app (`StatoCheckIn.punti`).
/// - I pasti extra non sono check-in: non entrano mai.
/// - Sotto [minimoCheckInPerCella] check-in la cella non ha percentuale
///   ("Dati insufficienti").

/// Una cella della griglia (o un totale di riga o colonna).
class CellaAderenza {
  CellaAderenza({this.tipo, this.giornoSettimana});

  /// `null` = totale di tutti i tipi (colonna).
  final TipoPasto? tipo;

  /// 1 = lunedì … 7 = domenica; `null` = totale di tutti i giorni (riga).
  final int? giornoSettimana;

  final Map<StatoCheckIn, int> conteggi = {
    for (final s in StatoCheckIn.values) s: 0,
  };

  double _punti = 0;

  void aggiungi(StatoCheckIn stato) {
    conteggi[stato] = conteggi[stato]! + 1;
    _punti += stato.punti;
  }

  int get numero => conteggi.values.fold(0, (a, b) => a + b);

  bool get sufficiente => numero >= minimoCheckInPerCella;

  /// Media dei punti (0-1), anche sotto soglia (per i test e il dettaglio).
  double? get media => numero == 0 ? null : _punti / numero;

  /// Media da **mostrare**: `null` sotto soglia.
  double? get percentuale => sufficiente ? media : null;

  /// "Cena del venerdì", "Pranzo della domenica", "Cena (tutti i giorni)".
  String get nome {
    final t = tipo?.etichetta ?? 'Tutti i pasti';
    final g = giornoSettimana;
    if (g == null) return '$t (tutti i giorni)';
    final giorno = GiorniSettimana.nome(g).toLowerCase();
    return '$t ${g == DateTime.sunday ? 'della' : 'del'} $giorno';
  }
}

/// Risultato del calcolo per un periodo.
class AderenzaPerPasto {
  AderenzaPerPasto._(this.tipi, this._celle, this._perTipo);

  /// Tipi di pasto con almeno un check-in, in ordine della giornata.
  final List<TipoPasto> tipi;
  final Map<(TipoPasto, int), CellaAderenza> _celle;
  final Map<TipoPasto, CellaAderenza> _perTipo;

  CellaAderenza cella(TipoPasto tipo, int giornoSettimana) =>
      _celle[(tipo, giornoSettimana)] ??
      CellaAderenza(tipo: tipo, giornoSettimana: giornoSettimana);

  /// Totale del tipo di pasto su tutti i giorni.
  CellaAderenza totale(TipoPasto tipo) =>
      _perTipo[tipo] ?? CellaAderenza(tipo: tipo);

  int get numero => _perTipo.values.fold(0, (a, c) => a + c.numero);

  bool get vuoto => numero == 0;

  /// `true` se nessuna cella (tipo × giorno) ha abbastanza check-in.
  bool get insufficiente => !_celle.values.any((c) => c.sufficiente);

  /// I punti deboli: celle con abbastanza dati e media sotto la soglia del
  /// verde, dalla peggiore; al massimo [limite].
  List<CellaAderenza> puntiDeboli({int limite = 3}) {
    final candidate = [
      for (final c in _celle.values)
        if (c.sufficiente && c.media! < sogliaVerde) c,
    ]..sort((a, b) => a.media!.compareTo(b.media!));
    return candidate.take(limite).toList();
  }
}

/// Calcola la griglia dai [giorni] dello storico, considerando solo i giorni
/// tra [dal] e [al] compresi.
AderenzaPerPasto aderenzaPerPasto(
  Iterable<GiornoStorico> giorni, {
  required DateTime dal,
  required DateTime al,
}) {
  final inizio = soloData(dal);
  final fine = soloData(al);
  final celle = <(TipoPasto, int), CellaAderenza>{};
  final perTipo = <TipoPasto, CellaAderenza>{};
  for (final g in giorni) {
    final d = soloData(g.data);
    if (d.isBefore(inizio) || d.isAfter(fine)) continue;
    // Solo check-in (g.voci); i pasti extra sono in g.extra e restano fuori.
    for (final v in g.voci) {
      celle
          .putIfAbsent((
            v.tipo,
            d.weekday,
          ), () => CellaAderenza(tipo: v.tipo, giornoSettimana: d.weekday))
          .aggiungi(v.checkIn.stato);
      perTipo
          .putIfAbsent(v.tipo, () => CellaAderenza(tipo: v.tipo))
          .aggiungi(v.checkIn.stato);
    }
  }
  final tipi = [
    for (final t in TipoPasto.values)
      if (perTipo.containsKey(t)) t,
  ];
  return AderenzaPerPasto._(tipi, celle, perTipo);
}
