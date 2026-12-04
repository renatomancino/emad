import '../modelli/check_in.dart';

/// Indice di aderenza giornaliero (CLAUDE.md, regola 2; RAD §3.2, "Regola di
/// aderenza"): media dei punti dei pasti **previsti** del giorno. Un pasto
/// senza check-in vale 0; i pasti extra (RF_GD_6) non sono check-in e non
/// entrano mai nel calcolo.
///
/// TODO(RM): interfaccia provvisoria concordata con la scheda "Calcolo
/// aderenza, semaforo e dashboard". Quella scheda aggiunge il semaforo (media
/// degli ultimi 3 giorni e soglie): deve usare questa stessa funzione, così
/// sezione Andamento, storico e dashboard danno lo stesso numero.
///
/// [pastiPrevisti] sono gli id dei pasti del piano per quel giorno; dei
/// [checkIn] contano solo quelli di quei pasti (uno per pasto). Restituisce
/// `null` se il giorno non ha pasti previsti (nessun indice, non 0).
double? aderenzaGiorno(
  Iterable<String> pastiPrevisti,
  Iterable<CheckIn> checkIn,
) {
  final previsti = pastiPrevisti.toSet();
  if (previsti.isEmpty) return null;
  final puntiPerPasto = <String, double>{
    for (final c in checkIn)
      if (previsti.contains(c.pastoId)) c.pastoId: c.stato.punti,
  };
  final somma = puntiPerPasto.values.fold<double>(0, (a, b) => a + b);
  return somma / previsti.length;
}

/// Media di più indici giornalieri (per una settimana o un periodo); i giorni
/// senza indice (`null`, nessun pasto previsto) non contano. `null` se non
/// resta nessun giorno.
double? mediaAderenza(Iterable<double?> indici) {
  final validi = [for (final i in indici) ?i];
  if (validi.isEmpty) return null;
  return validi.reduce((a, b) => a + b) / validi.length;
}
