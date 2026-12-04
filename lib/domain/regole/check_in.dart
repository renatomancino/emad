import '../modelli/check_in.dart';

/// Regole del check-in (UC_GD_1, RF_GD_3): funzioni pure, usate dalla
/// sezione Oggi e dai repository. Le costanti [DA CONFERMARE] stanno qui.

/// Giorni dopo quello del pasto in cui il check-in si può ancora registrare o
/// correggere: 1 = "entro il giorno successivo". [DA CONFERMARE]
///
/// Deve restare uguale a `public.giorni_correzione_checkin()` (migrazione
/// 002), che applica lo stesso limite nelle policy RLS.
const int giorniCorrezioneCheckIn = 1;

/// Lunghezza massima della nota breve scritta dal paziente (il database ne
/// accetta 280; l'app ne chiede meno per tenerla davvero breve).
const int lunghezzaMassimaNota = 140;

/// Solo la data (mezzanotte locale) di [d].
DateTime soloData(DateTime d) => DateTime(d.year, d.month, d.day);

/// Il pasto del giorno [data] si può segnare o correggere [adesso]?
/// Vero da quel giorno fino alla fine del giorno successivo; mai nel futuro.
bool checkInModificabile(DateTime data, DateTime adesso) {
  final giorno = soloData(data);
  final oggi = soloData(adesso);
  if (giorno.isAfter(oggi)) return false;
  return !giorno.isBefore(
    oggi.subtract(const Duration(days: giorniCorrezioneCheckIn)),
  );
}

/// Messaggio della correzione oltre il termine (UC_GD_1, flusso 3.11).
const String messaggioCorrezioneScaduta =
    'Questo check-in non si può più cambiare: si corregge al massimo entro il '
    'giorno successivo al pasto.';

/// Controlla una scelta prima di inviarla; restituisce il messaggio o `null`.
String? validaCheckIn(CheckIn c) {
  switch (c.stato) {
    case StatoCheckIn.alternativa:
      if (c.alternativaId == null) return 'Scegli una delle alternative.';
    case StatoCheckIn.fuoriPiano:
      final senzaEtichetta = c.etichetta == null || c.etichetta!.trim().isEmpty;
      final senzaNota = c.nota == null || c.nota!.trim().isEmpty;
      // RF_GD_7: un'etichetta rapida oppure una nota breve.
      if (senzaEtichetta && senzaNota) {
        return 'Scegli un\'etichetta o scrivi una nota breve.';
      }
    case StatoCheckIn.seguito:
    case StatoCheckIn.saltato:
      break;
  }
  if (c.stato != StatoCheckIn.alternativa && c.alternativaId != null) {
    return 'L\'alternativa vale solo con lo stato "Alternativa".';
  }
  if (c.stato != StatoCheckIn.fuoriPiano && c.etichetta != null) {
    return 'L\'etichetta vale solo con lo stato "Fuori piano".';
  }
  if ((c.nota ?? '').length > lunghezzaMassimaNota) {
    return 'La nota può avere al massimo $lunghezzaMassimaNota caratteri.';
  }
  return null;
}

/// Nota scritta dall'utente: spazi tolti, vuota = `null`.
String? pulisciNota(String? testo) {
  final t = testo?.trim() ?? '';
  return t.isEmpty ? null : t;
}

/// Controlla un pasto extra prima di inviarlo (UC_GD_2): serve un'etichetta
/// o una nota (come il vincolo `pasti_extra_descritto`).
String? validaPastoExtra({String? etichetta, String? nota}) {
  if (pulisciNota(etichetta) == null && pulisciNota(nota) == null) {
    return 'Scegli un\'etichetta o scrivi una nota breve.';
  }
  if ((nota ?? '').length > lunghezzaMassimaNota) {
    return 'La nota può avere al massimo $lunghezzaMassimaNota caratteri.';
  }
  return null;
}
