import 'package:flutter/foundation.dart';

import '../modelli/visita.dart';

/// Agenda delle visite (UC_GV_1-UC_GV_4, RF_GV_1-RF_GV_9). Un solo
/// repository per i due ruoli: cosa si può chiamare dipende da chi è
/// collegato (la RLS e le RPC del database lo verificano comunque).
/// Avvisa i listener dopo ogni modifica.
///
/// Gli errori delle operazioni sono `ErroreOperazione` con `codice`:
/// CN003 slot non più disponibile, CN004 visita futura già presente, CN005
/// fuori finestra/disponibilità o data nel passato, CN006 oltre il termine di
/// annullamento, CN007 operazione non consentita, CN014 disponibilità non
/// valida, 'rete' senza connessione.
abstract class AgendaRepository extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // Nutrizionista
  // ---------------------------------------------------------------------------

  /// Disponibilità settimanale e durata della visita del nutrizionista
  /// collegato (UC_GV_3).
  Future<DisponibilitaSettimanale> disponibilita();

  /// Sostituisce giorni, fasce e durata (RPC `salva_disponibilita`). Le
  /// visite già fissate non si spostano (RF_GV_6).
  Future<void> salvaDisponibilita(DisponibilitaSettimanale d);

  /// Visite del nutrizionista che toccano il periodo tra le date [da] e [a]
  /// (giorni di Roma, estremi inclusi), annullate comprese (il calendario le
  /// mostra barrate); con [pazienteId] solo quelle del paziente (RF_GV_2).
  Future<List<Visita>> visite({
    required DateTime da,
    required DateTime a,
    String? pazienteId,
  });

  /// Tutte le visite di un paziente (prossima e ultima visita, RF_GV_3).
  Future<List<Visita>> visitePaziente(String pazienteId);

  /// Fissa una visita (UC_GV_1): [inizio] di norma è uno slot libero;
  /// fuori disponibilità è consentito al nutrizionista. Lancia CN003/23P01
  /// (orario occupato), CN004 (il paziente ha già una visita futura), CN005
  /// (data nel passato). La visita ha durata [durataMin] o, se nulla, quella
  /// della disponibilità.
  Future<Visita> fissa({
    required String pazienteId,
    required DateTime inizio,
    int? durataMin,
    String? nota,
  });

  /// Sposta una visita (RF_GV_4): una Prenotata diventa Fissata (SCD_2).
  Future<void> sposta(String visitaId, DateTime nuovoInizio);

  /// Annulla una visita (RF_GV_4): lo slot torna libero.
  Future<void> annulla(String visitaId);

  /// Segna Svolta una visita già iniziata (SCD_2).
  Future<void> segnaSvolta(String visitaId);

  /// Finestra di prenotazione di un paziente, `null` se non impostata
  /// (RF_GV_7).
  Future<FinestraPrenotazione?> finestra(String pazienteId);

  /// Imposta la finestra di prenotazione di un paziente (RF_GV_7).
  Future<void> salvaFinestra(String pazienteId, FinestraPrenotazione f);

  /// Le visite di cui è passata la fine diventano Svolte (SCD_2); vale per
  /// il nutrizionista e per il paziente che chiamano. Restituisce quante.
  Future<int> segnaVisiteSvolte();

  // ---------------------------------------------------------------------------
  // Paziente
  // ---------------------------------------------------------------------------

  /// Disponibilità del proprio nutrizionista (base degli slot, UC_GV_4).
  Future<DisponibilitaSettimanale> disponibilitaDelMioNutrizionista();

  /// Le visite del paziente collegato, anche passate e annullate (RF_GV_5).
  Future<List<Visita>> mieVisite();

  /// La propria finestra di prenotazione, `null` se non impostata.
  Future<FinestraPrenotazione?> miaFinestra();

  /// Intervalli già occupati del proprio nutrizionista tra le date [da] e
  /// [a] (giorni di Roma), senza sapere da chi (RNF_A_6, SD_5).
  Future<List<Intervallo>> intervalliOccupati({
    required DateTime da,
    required DateTime a,
  });

  /// Prenota uno slot: confermata subito se è ancora libero (RF_GV_8). CN003
  /// se lo hanno preso nel frattempo.
  Future<Visita> prenota(DateTime inizio);

  /// Annulla la propria visita fino a 24 ore prima (RF_GV_9); CN006 oltre.
  Future<void> annullaMia(String visitaId);

  /// Sposta la propria visita fino a 24 ore prima in un altro slot della
  /// finestra, in modo atomico (RF_GV_9); CN006 oltre il termine.
  Future<void> spostaMia(String visitaId, DateTime nuovoInizio);

  /// Crea l'avviso "puoi prenotare" se la finestra si è aperta (RF_GN_5);
  /// restituisce quanti nuovi.
  Future<int> avvisiFinestra();
}
