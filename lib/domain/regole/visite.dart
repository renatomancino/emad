/// Regole delle visite (UC_GV_1-UC_GV_4, RF_GV_1-RF_GV_9, SCD_2). Funzioni
/// pure: le prova test/visite_test.dart. Valori **[DA CONFERMARE]** come
/// costanti, modificabili in questo solo punto (CLAUDE.md regola 7).
library;

import '../modelli/visita.dart';
import 'fuso_agenda.dart';

/// [DA CONFERMARE] Il paziente annulla o sposta la propria visita fino a
/// questo numero di ore prima (RF_GV_9). Stesso valore di
/// `public.ore_minime_annullamento()` (migrazione 001).
const int oreMinimeAnnullamento = 24;

/// [DA CONFERMARE] Finestra di prenotazione predefinita (RF_GV_7): si apre
/// questi giorni dopo l'ultima visita ("di norma circa un mese")...
const int giorniAperturaFinestraDopoUltimaVisita = 28;

/// ...e resta aperta per questi giorni.
const int giorniDurataFinestra = 14;

/// Quanti giorni di slot si mostrano al paziente al massimo (il database
/// limita `intervalli_occupati` a 120).
const int giorniMassimiSlot = 60;

/// "14/01 alle 14:30" in ora di Roma: la data nei titoli degli avvisi sulle
/// visite (stesso formato di `privato.notifica_visita`, migrazione 015).
String testoQuandoVisita(DateTime inizio) {
  final r = inRoma(inizio);
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${d2(r.day)}/${d2(r.month)} alle ${d2(r.hour)}:${d2(r.minute)}';
}

/// Transizioni ammesse tra gli stati di una visita (SCD_2). Lo spostamento è
/// una transizione da Fissata/Prenotata a sé stessa (una Prenotata spostata
/// dal nutrizionista diventa Fissata); Annullata e Svolta sono finali.
bool transizioneConsentita(StatoVisita da, StatoVisita a) => switch (da) {
  StatoVisita.fissata => a != StatoVisita.prenotata,
  StatoVisita.prenotata => true,
  StatoVisita.annullata || StatoVisita.svolta => false,
};

/// Stato dopo che il nutrizionista sposta una visita (SCD_2): una Prenotata
/// diventa Fissata.
StatoVisita statoDopoSpostamentoDelNutrizionista(StatoVisita s) =>
    s == StatoVisita.prenotata ? StatoVisita.fissata : s;

/// Il paziente può ancora annullare o spostare [v] (RF_GV_9)?
bool pazientePuoModificare(Visita v, DateTime adesso) =>
    v.attiva &&
    v.inizio.difference(adesso) >= const Duration(hours: oreMinimeAnnullamento);

/// Una visita attiva già iniziata si può segnare come svolta (SCD_2).
bool puoSegnareSvolta(Visita v, DateTime adesso) =>
    v.attiva && !v.inizio.isAfter(adesso);

/// Visita attiva già finita: diventa Svolta da sola (RPC
/// `segna_visite_svolte`).
bool daSegnareSvolta(Visita v, DateTime adesso) =>
    v.attiva && !v.fine.isAfter(adesso);

/// Prossima visita attiva non ancora terminata, la più vicina.
Visita? prossimaVisita(Iterable<Visita> visite, DateTime adesso) {
  Visita? migliore;
  for (final v in visite) {
    if (!v.futura(adesso)) continue;
    if (migliore == null || v.inizio.isBefore(migliore.inizio)) migliore = v;
  }
  return migliore;
}

/// Ultima visita già svolta (o in corso di chiusura): la più recente non
/// annullata già passata (RF_GV_3).
Visita? ultimaVisita(Iterable<Visita> visite, DateTime adesso) {
  Visita? migliore;
  for (final v in visite) {
    if (v.stato == StatoVisita.annullata || v.inizio.isAfter(adesso)) continue;
    if (migliore == null || v.inizio.isAfter(migliore.inizio)) migliore = v;
  }
  return migliore;
}

/// Finestra predefinita (RF_GV_7): [giorniAperturaFinestraDopoUltimaVisita]
/// giorni dopo l'[ultimaVisita] per [giorniDurataFinestra] giorni. Senza
/// visite precedenti si apre oggi. Date di calendario (Roma).
FinestraPrenotazione finestraPredefinita({
  DateTime? ultimaVisita,
  required DateTime oggi,
}) {
  final base = DateTime(oggi.year, oggi.month, oggi.day);
  final dal = ultimaVisita == null
      ? base
      : () {
          final u = dataRoma(ultimaVisita);
          return DateTime(
            u.year,
            u.month,
            u.day + giorniAperturaFinestraDopoUltimaVisita,
          );
        }();
  return FinestraPrenotazione(
    dal: dal,
    al: DateTime(dal.year, dal.month, dal.day + giorniDurataFinestra),
  );
}

/// Errore di una finestra, `null` se va bene.
String? validaFinestra(FinestraPrenotazione f) =>
    f.al.isBefore(f.dal) ? 'La data di fine precede quella di inizio.' : null;

/// Situazione della finestra di prenotazione di un paziente (UC_GV_4).
enum StatoFinestra { nonImpostata, nonAncoraAperta, aperta, chiusa }

StatoFinestra statoFinestra(FinestraPrenotazione? f, DateTime adesso) {
  if (f == null) return StatoFinestra.nonImpostata;
  final oggi = dataRoma(adesso);
  if (oggi.isBefore(f.dal)) return StatoFinestra.nonAncoraAperta;
  if (oggi.isAfter(f.al)) return StatoFinestra.chiusa;
  return StatoFinestra.aperta;
}

/// Il paziente può prenotare: finestra aperta e nessuna visita futura
/// (UC_GV_4, condizioni di ingresso).
bool puoPrenotare({
  required FinestraPrenotazione? finestra,
  required Iterable<Visita> visite,
  required DateTime adesso,
}) =>
    statoFinestra(finestra, adesso) == StatoFinestra.aperta &&
    prossimaVisita(visite, adesso) == null;
