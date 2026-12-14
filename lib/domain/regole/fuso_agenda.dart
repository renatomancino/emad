/// Fuso orario dell'agenda (CLAUDE.md regola 7, scheda "Disponibilità"):
/// giorni, fasce e slot sono sempre in **ora locale italiana** (Europe/Rome),
/// anche a cambio ora legale, qualunque sia il fuso del telefono. È lo stesso
/// fuso usato dal database (`public.fuso_orario()`, migrazione 002).
library;

import 'package:timezone/data/latest.dart' as dati_fusi;
import 'package:timezone/timezone.dart' as tz;

bool _inizializzato = false;

/// Fuso dell'agenda (Europe/Rome); carica il database dei fusi al primo uso.
tz.Location get fusoAgenda {
  if (!_inizializzato) {
    dati_fusi.initializeTimeZones();
    _inizializzato = true;
  }
  return tz.getLocation('Europe/Rome');
}

/// [d] espresso in ora di Roma: `hour`, `day`, `weekday` ecc. sono quelli
/// di Roma. L'istante non cambia.
tz.TZDateTime inRoma(DateTime d) => tz.TZDateTime.from(d, fusoAgenda);

/// L'istante in cui in Italia sono le [ora]:[minuto] del giorno
/// [anno]-[mese]-[giorno]; `null` se quell'ora locale non esiste (cambio
/// all'ora legale: tra le 02:00 e le 03:00 dell'ultima domenica di marzo).
DateTime? istanteRoma(int anno, int mese, int giorno, int ora, int minuto) {
  final d = tz.TZDateTime(fusoAgenda, anno, mese, giorno, ora, minuto);
  if (d.hour != ora || d.minute != minuto || d.day != giorno) return null;
  return d;
}

/// Data (senza ora) in cui cade [istante] in Italia.
DateTime dataRoma(DateTime istante) {
  final r = inRoma(istante);
  return DateTime(r.year, r.month, r.day);
}

/// Minuti dalla mezzanotte di Roma di [istante].
int minutiDelGiornoRoma(DateTime istante) {
  final r = inRoma(istante);
  return r.hour * 60 + r.minute;
}
