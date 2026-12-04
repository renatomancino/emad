import 'package:flutter/foundation.dart';

import '../modelli/check_in.dart';
import '../modelli/pasto_extra.dart';
import '../modelli/storico.dart';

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

  /// Giorni per pagina dello storico (scheda Storico: "14 giorni alla volta").
  static const giorniPerPagina = 14;

  /// Una pagina dello storico (UC_GD_3, RF_GD_8): i giorni con check-in o
  /// pasti extra negli ultimi [giorniPerPagina] giorni fino ad [al] compreso,
  /// dal più recente, con i commenti del nutrizionista. Sola lettura.
  Future<PaginaStorico> storico(String pazienteId, {required DateTime al});

  /// I giorni con check-in o pasti extra tra [dal] e [al] compresi, dal più
  /// recente (sezione Andamento: aderenza del periodo, RF_GM_2, RF_GM_4).
  Future<List<GiornoStorico>> giorni(
    String pazienteId, {
    required DateTime dal,
    required DateTime al,
  });

  /// Gli ultimi [limite] commenti del nutrizionista sui check-in del
  /// paziente, dal più recente (RF_GM_4). Con `limite: null` tutti
  /// (schermata Commenti, UC_GC_2).
  Future<List<CommentoRecente>> ultimiCommenti(
    String pazienteId, {
    int? limite = 3,
  });
}
