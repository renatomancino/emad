/// Percorsi delle schermate (NP_1_PAZ e NP_2_NUT, RAD §3.4.5.1).
abstract final class Rotte {
  // Pubbliche (fuori dall'area protetta)
  static const caricamento = '/caricamento';
  static const accesso = '/accesso';
  static const registrazione = '/registrazione';
  static const recuperoPassword = '/recupero-password';

  /// Dopo il rientro dal link di reimpostazione password (UC_GA_4).
  static const nuovaPassword = '/nuova-password';

  /// Eliminazione dell'account (UC_GA_5): per tutti i ruoli.
  static const eliminaAccount = '/elimina-account';

  // Paziente: quattro sezioni nella barra inferiore (RNF_U_6)
  static const pazienteOggi = '/paziente/oggi';
  static const pazienteDieta = '/paziente/dieta';
  static const pazienteAndamento = '/paziente/andamento';

  /// Storico dei check-in, dentro Andamento (UC_GD_3, NP_1_PAZ).
  static const pazienteStorico = '/paziente/andamento/storico';

  /// Elenco completo dei commenti del nutrizionista (UC_GC_2, NP_1_PAZ).
  static const pazienteCommenti = '/paziente/andamento/commenti';
  static const pazienteVisite = '/paziente/visite';
  static const pazienteProfilo = '/paziente/profilo';
  static const pazienteCollegamento = '/paziente/collegamento';

  /// Elenco notifiche (campanella, UC_GN_1) e impostazione dei promemoria
  /// (UC_GN_2).
  static const pazienteNotifiche = '/paziente/notifiche';
  static const pazientePromemoria = '/paziente/promemoria';

  // Nutrizionista
  static const nutPazienti = '/nutrizionista/pazienti';
  static const nutInvito = '/nutrizionista/pazienti/invito';

  /// Dettaglio di un paziente (UC_GAD_2, NP_2_NUT).
  static String nutDettaglio(String pazienteId) =>
      '/nutrizionista/pazienti/$pazienteId';

  /// Obiettivi nutrizionali di un paziente (UC_GP_6).
  static String nutObiettivi(String pazienteId) =>
      '/nutrizionista/pazienti/$pazienteId/obiettivi';

  /// Andamento di un paziente: grafici e peso registrato in visita
  /// (UC_GM_1, UC_GM_2).
  static String nutAndamento(String pazienteId) =>
      '/nutrizionista/pazienti/$pazienteId/andamento';

  /// Editor del piano alimentare di un paziente (UC_GP_1).
  static String nutPiano(String pazienteId) =>
      '/nutrizionista/pazienti/$pazienteId/piano';
  static const nutCalendario = '/nutrizionista/calendario';

  /// Calendario già filtrato su un paziente (UC_GV_1): da qui si fissa o si
  /// sposta la sua visita.
  static String nutCalendarioPaziente(String pazienteId) =>
      '$nutCalendario?paziente=$pazienteId';
  static const nutDisponibilita = '/nutrizionista/disponibilita';
  static const nutProfilo = '/nutrizionista/profilo';

  /// Elenco notifiche del nutrizionista (avvisi di inattività, RF_GN_3).
  static const nutNotifiche = '/nutrizionista/notifiche';
  static const nutAlimenti = '/nutrizionista/profilo/alimenti';
  static const nutAlimentoNuovo = '/nutrizionista/profilo/alimenti/nuovo';

  static const pubbliche = {accesso, registrazione, recuperoPassword};
}
