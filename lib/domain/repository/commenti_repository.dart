import 'package:flutter/foundation.dart';

import '../modelli/storico.dart';

/// Commenti del nutrizionista ai check-in dei suoi pazienti (UC_GC_1,
/// SC_GC_1, SD_3, RF_GC_1). Non è una chat: il paziente li legge (storico e
/// andamento) ma non risponde. L'elenco per paziente è
/// `CheckInRepository.ultimiCommenti` (e i commenti di ogni check-in
/// arrivano con lo storico). Avvisa i listener dopo ogni salvataggio.
///
/// Lato paziente (UC_GC_2, RF_GC_2): conteggio dei commenti non letti
/// (badge sulla voce Andamento) e "segna come letti" all'apertura della
/// schermata Commenti. Il paziente non può modificare né cancellare un
/// commento: cambia solo `letto_il` (migrazione 013).
///
/// Il testo dei commenti non si scrive mai nei log.
abstract class CommentiRepository extends ChangeNotifier {
  /// Scrive un commento sul check-in [checkInId] e, nel database, la
  /// notifica al paziente (RF_GN_6). Lancia `ErroreOperazione` (testo non
  /// valido, paziente non collegato o archiviato, rete).
  Future<CommentoCheckIn> crea(String checkInId, String testo);

  /// Modifica un proprio commento entro `minutiModificaCommento` minuti;
  /// oltre lancia `ErroreOperazione` con codice `modifica_scaduta`.
  Future<CommentoCheckIn> modifica(String commentoId, String testo);

  /// Quanti commenti del nutrizionista il paziente non ha ancora letto.
  Future<int> nonLetti(String pazienteId);

  /// Segna come letti tutti i commenti del paziente (UC_GC_2, apertura della
  /// schermata Commenti); restituisce quanti erano nuovi. Avvisa i listener.
  Future<int> segnaLetti(String pazienteId);
}
