import 'package:flutter/foundation.dart';

import '../modelli/notifica.dart';

/// Notifiche nella tabella `notifiche` (campanella) e preferenze dei
/// promemoria (UC_GN_1, UC_GN_2, RF_GN_2, RF_GN_3, RF_GN_6). Le righe le crea
/// il database (commento, nuovo piano, inattività, visite); l'app le legge
/// all'apertura. Avvisa i listener quando cambia lo stato di lettura o le
/// preferenze. Nessun testo di notifica nei log.
abstract class NotificheRepository extends ChangeNotifier {
  /// Notifiche dell'utente collegato, dalla più recente.
  Future<List<Notifica>> elenco({int limite = 50});

  /// Quante non lette (badge della campanella).
  Future<int> nonLette();

  Future<void> segnaLetta(String id);

  Future<void> segnaTutteLette();

  /// Notifiche non ancora mostrate come notifica locale (esito
  /// 'programmata') di tipi che vanno sul telefono.
  Future<List<Notifica>> daConsegnare();

  /// Le segna mostrate (esito 'inviata'): non si ripetono.
  Future<void> segnaConsegnate(Iterable<String> ids);

  /// Preferenze dei promemoria dell'utente collegato (predefinite se non
  /// ancora salvate).
  Future<PreferenzeNotifiche> preferenze();

  Future<void> salvaPreferenze(PreferenzeNotifiche p);

  /// Inizio della prossima visita futura del paziente, se c'è (RF_GN_4).
  Future<DateTime?> prossimaVisita(String pazienteId);

  /// Solo nutrizionista: crea gli avvisi "paziente senza check-in da 3+
  /// giorni" (RF_GN_3); restituisce quanti nuovi.
  Future<int> aggiornaAvvisiInattivita();
}
