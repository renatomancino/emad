import 'package:flutter/foundation.dart';

import '../modelli/check_in.dart';
import '../modelli/pasto_extra.dart';

/// Check-in dei pasti del paziente (UC_GD_1, RF_GD_1–RF_GD_4, SD_1).
///
/// Un check-in risulta registrato **solo dopo la conferma del server**
/// (RNF_A_1): [registra] restituisce la riga salvata oppure lancia
/// `ErroreOperazione`, e in quel caso nulla è cambiato. Avvisa i listener
/// dopo ogni salvataggio riuscito (sezione Oggi, storico, andamento).
abstract class CheckInRepository extends ChangeNotifier {
  /// I check-in del paziente per i pasti del giorno [data].
  Future<List<CheckIn>> delGiorno(String pazienteId, DateTime data);

  /// Registra o corregge il check-in di un pasto: una sola riga per paziente,
  /// pasto e data (il secondo invio aggiorna quella esistente). Lancia
  /// `ErroreOperazione` con codice `correzione_scaduta` oltre il termine
  /// (UC_GD_1, flusso 3.11) e con codice `rete` se il server non risponde.
  Future<CheckIn> registra(String pazienteId, CheckIn checkIn);

  /// I pasti extra segnalati dal paziente nel giorno [data] (RF_GD_6).
  Future<List<PastoExtra>> extraDelGiorno(String pazienteId, DateTime data);

  /// Registra un pasto extra (UC_GD_2): una riga distinta, senza stato né
  /// punti. Lancia `ErroreOperazione` se il server non conferma.
  Future<PastoExtra> registraExtra(String pazienteId, PastoExtra extra);
}
