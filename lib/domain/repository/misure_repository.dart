import 'package:flutter/foundation.dart';

import '../modelli/misura_peso.dart';

/// Misure di peso (UC_GM_1, RF_GM_1): le usa il paziente e, durante la
/// visita, il nutrizionista per i propri pazienti (stesse policy RLS).
/// Avvisa i listener dopo ogni salvataggio.
abstract class MisureRepository extends ChangeNotifier {
  /// Le misure del paziente, dalla più vecchia.
  Future<List<MisuraPeso>> pesi(String pazienteId);

  /// Registra il peso del giorno [data]. Se c'è già una misura quel giorno
  /// lancia `ErroreOperazione` con codice `peso_esistente`, a meno che
  /// [sostituisci] sia vero (la seconda misura sostituisce la prima, dopo
  /// conferma). Una misura inserita da un'altra persona non si sostituisce
  /// (codice `peso_altrui`).
  Future<MisuraPeso> registraPeso(
    String pazienteId, {
    required DateTime data,
    required double valoreKg,
    bool sostituisci = false,
  });
}
