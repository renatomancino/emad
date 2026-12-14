/// Generazione degli slot liberi (RF_GV_6, RF_GV_8, UC_GV_3, SC_GV_3).
/// Funzioni pure: le prova test/slot_test.dart.
///
/// È l'**unica** implementazione degli slot, usata sia dal calendario del
/// nutrizionista sia dalla prenotazione del paziente (D59). Il database
/// ricontrolla sempre lo slot al momento di prenotare
/// (`privato.verifica_slot`, migrazione 015) con la stessa regola:
/// - gli slot partono dall'inizio di ogni fascia e si susseguono ogni
///   `durataMin` minuti;
/// - uno slot deve stare per intero nella fascia: l'ultimo, se incompleto,
///   non esiste;
/// - gli orari sono locali (Europe/Rome): a cambio ora legale uno slot a
///   un'ora locale inesistente (02:30 dell'ultima domenica di marzo) non
///   viene generato.
library;

import '../modelli/visita.dart';
import 'fuso_agenda.dart';

/// Slot liberi tra le date [da] e [a] (giorni di calendario di Roma, estremi
/// inclusi), dati la [disponibilita] e gli intervalli [occupati] (visite
/// fissate o prenotate). Con [adesso] si scartano gli slot già iniziati.
/// Ordinati per inizio.
List<Slot> generaSlot({
  required DisponibilitaSettimanale disponibilita,
  required Iterable<Intervallo> occupati,
  required DateTime da,
  required DateTime a,
  DateTime? adesso,
}) {
  final durata = disponibilita.durataMin;
  if (durata <= 0 || disponibilita.vuota) return const [];
  final inizio = DateTime.utc(da.year, da.month, da.day);
  final fine = DateTime.utc(a.year, a.month, a.day);
  final risultato = <Slot>[];
  for (
    var giorno = inizio;
    !giorno.isAfter(fine);
    giorno = DateTime.utc(giorno.year, giorno.month, giorno.day + 1)
  ) {
    for (final fascia in disponibilita.delGiorno(giorno.weekday)) {
      for (
        var m = fascia.inizioMin;
        m + durata <= fascia.fineMin;
        m += durata
      ) {
        final start = istanteRoma(
          giorno.year,
          giorno.month,
          giorno.day,
          m ~/ 60,
          m % 60,
        );
        if (start == null) continue;
        if (adesso != null && !start.isAfter(adesso)) continue;
        final slot = Slot(start, start.add(Duration(minutes: durata)));
        if (occupati.any(slot.sovrapposto)) continue;
        risultato.add(slot);
      }
    }
  }
  risultato.sort((x, y) => x.inizio.compareTo(y.inizio));
  return risultato;
}

/// Slot raggruppati per giorno di Roma (per l'elenco del paziente).
Map<DateTime, List<Slot>> raggruppaPerGiorno(Iterable<Slot> slot) {
  final mappa = <DateTime, List<Slot>>{};
  for (final s in slot) {
    (mappa[dataRoma(s.inizio)] ??= []).add(s);
  }
  return mappa;
}

/// Errore di una [FasciaOraria] o di un insieme di fasce, `null` se vanno
/// bene (UC_GV_3: "ora di fine precedente all'ora di inizio" e fasce
/// sovrapposte). Stessi controlli della RPC `salva_disponibilita`.
String? validaFasce(Iterable<FasciaOraria> fasce) {
  final tutte = fasce.toList();
  for (final f in tutte) {
    if (f.giorno < 1 || f.giorno > 7) return 'Giorno non valido.';
    if (f.inizioMin < 0 || f.fineMin > 24 * 60) return 'Orario non valido.';
    if (f.fineMin <= f.inizioMin) {
      return 'L\'ora di fine deve essere successiva a quella di inizio.';
    }
  }
  for (var i = 0; i < tutte.length; i++) {
    for (var j = i + 1; j < tutte.length; j++) {
      final a = tutte[i];
      final b = tutte[j];
      if (a.giorno == b.giorno &&
          a.inizioMin < b.fineMin &&
          b.inizioMin < a.fineMin) {
        return 'Le fasce dello stesso giorno non possono sovrapporsi.';
      }
    }
  }
  return null;
}

/// Durate della visita proposte nella schermata Disponibilità (minuti);
/// il database accetta da 10 a 240.
const durateVisitaProposte = [30, 45, 60, 90];

/// Limiti accettati dal database (colonna `durata_visita_min`).
const durataVisitaMinima = 10;
const durataVisitaMassima = 240;

/// Quanti slot ci sono in una fascia (l'ultimo incompleto non conta).
int slotInFascia(FasciaOraria f, int durataMin) =>
    durataMin <= 0 ? 0 : (f.fineMin - f.inizioMin) ~/ durataMin;
