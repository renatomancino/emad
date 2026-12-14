/// Regole di promemoria e notifiche (UC_GN_1, UC_GN_2, SC_GN_1,
/// RF_GN_1-RF_GN_4). Funzioni pure: le prova test/notifiche_test.dart.
/// Nei testi nessun dato sanitario: solo "è ora del check-in del pranzo",
/// mai alimenti, quantità o peso.
library;

import '../modelli/check_in.dart';
import '../modelli/notifica.dart';
import '../modelli/piano_alimentare.dart';
import 'fuso_agenda.dart';

/// Orario del promemoria per tipo di pasto (scheda: colazione 8:00,
/// spuntini 11:00 e 17:00, pranzo 13:00, cena 20:00). Costanti modificabili
/// in questo solo punto.
const Map<TipoPasto, ({int ora, int minuto})> orariPromemoriaPasto = {
  TipoPasto.colazione: (ora: 8, minuto: 0),
  TipoPasto.spuntino: (ora: 11, minuto: 0),
  TipoPasto.pranzo: (ora: 13, minuto: 0),
  TipoPasto.merenda: (ora: 17, minuto: 0),
  TipoPasto.cena: (ora: 20, minuto: 0),
};

/// Giorni per cui si programmano i promemoria dei pasti. Sono notifiche
/// singole (non ripetute): così si salta il pasto già segnato e, se il
/// piano cambia, si riprogramma tutto. Si rinnovano a ogni apertura.
const int giorniPromemoriaProgrammati = 7;

/// Ore prima della visita per il promemoria (RF_GN_4).
const int orePromemoriaVisita = 24;

/// [DA CONFERMARE] Giorni senza check-in dopo cui il nutrizionista riceve
/// un avviso (RF_GN_3). Lo stesso valore è in
/// `public.giorni_senza_checkin_avviso()` (migrazione 014).
const int giorniSenzaCheckInAvviso = 3;

/// Titolo comune delle notifiche locali.
const titoloNotifica = 'Cenato';

/// Id delle notifiche locali: pasti 1000-1099, visita 2000, prova 9999.
const int idPromemoriaVisita = 2000;
const int idNotificaProva = 9999;
const int _basePasti = 1000;

/// Id dei promemoria dei pasti (per annullarli tutti).
Iterable<int> get idPromemoriaPasti => [
  for (var g = 0; g < giorniPromemoriaProgrammati; g++)
    for (final t in TipoPasto.values) idPromemoriaPasto(g, t),
];

int idPromemoriaPasto(int giornoDaOggi, TipoPasto tipo) =>
    _basePasti + giornoDaOggi * 10 + tipo.index;

/// Testo del promemoria: generico, senza contenuto del pasto.
String testoPromemoriaPasto(TipoPasto t) =>
    'È ora del check-in ${switch (t) {
      TipoPasto.colazione => 'della colazione',
      TipoPasto.spuntino => 'dello spuntino',
      TipoPasto.pranzo => 'del pranzo',
      TipoPasto.merenda => 'della merenda',
      TipoPasto.cena => 'della cena',
    }}.';

/// Orario del promemoria di [tipo] nel giorno [giorno].
DateTime orarioPromemoria(DateTime giorno, TipoPasto tipo) {
  final o = orariPromemoriaPasto[tipo]!;
  return DateTime(giorno.year, giorno.month, giorno.day, o.ora, o.minuto);
}

/// Promemoria dei pasti da programmare da [adesso] per
/// [giorniPromemoriaProgrammati] giorni (RF_GN_1, RF_GN_2, SC_GN_1):
/// - solo i pasti previsti dal [piano] in quel giorno della settimana;
/// - solo i tipi attivi nelle [preferenze] (niente se l'interruttore
///   generale è spento);
/// - niente orari già passati e niente pasti di oggi già segnati
///   ([pastiSegnatiOggi]: id dei pasti con check-in oggi).
List<PromemoriaLocale> promemoriaPasti({
  required PianoAlimentare? piano,
  required PreferenzeNotifiche preferenze,
  required DateTime adesso,
  Set<String> pastiSegnatiOggi = const {},
}) {
  if (piano == null || !preferenze.promemoriaPasti) return const [];
  final oggi = DateTime(adesso.year, adesso.month, adesso.day);
  final inizio = DateTime(
    piano.dataInizio.year,
    piano.dataInizio.month,
    piano.dataInizio.day,
  );
  final risultato = <PromemoriaLocale>[];
  for (var g = 0; g < giorniPromemoriaProgrammati; g++) {
    final giorno = DateTime(oggi.year, oggi.month, oggi.day + g);
    if (giorno.isBefore(inizio)) continue;
    final pasti = piano.giorno(giorno.weekday)?.pasti ?? const <PastoPiano>[];
    final tipi = <TipoPasto>{};
    for (final p in pasti) {
      if (!preferenze.pastoAttivo(p.tipo) || !tipi.add(p.tipo)) continue;
      if (g == 0 && pastiSegnatiOggi.contains(p.chiave)) continue;
      final quando = orarioPromemoria(giorno, p.tipo);
      if (!quando.isAfter(adesso)) continue;
      risultato.add(
        PromemoriaLocale(
          id: idPromemoriaPasto(g, p.tipo),
          quando: quando,
          titolo: titoloNotifica,
          testo: testoPromemoriaPasto(p.tipo),
        ),
      );
    }
  }
  risultato.sort((a, b) => a.quando.compareTo(b.quando));
  return risultato;
}

/// Id dei pasti di oggi già segnati, dai check-in del giorno.
Set<String> pastiSegnati(Iterable<CheckIn> checkInOggi) => {
  for (final c in checkInOggi) c.pastoId,
};

/// Promemoria della visita (RF_GN_4): [orePromemoriaVisita] ore prima.
/// `null` se le preferenze lo escludono, se non c'è visita o se quel
/// momento è già passato.
PromemoriaLocale? promemoriaVisita({
  required DateTime? inizioVisita,
  required PreferenzeNotifiche preferenze,
  required DateTime adesso,
}) {
  if (inizioVisita == null || !preferenze.promemoriaVisite) return null;
  final quando = inizioVisita.subtract(
    const Duration(hours: orePromemoriaVisita),
  );
  if (!quando.isAfter(adesso)) return null;
  // L'ora della visita è sempre quella di Roma, qualunque sia il fuso del
  // telefono (D59).
  final r = inRoma(inizioVisita);
  final ora =
      '${r.hour.toString().padLeft(2, '0')}:'
      '${r.minute.toString().padLeft(2, '0')}';
  return PromemoriaLocale(
    id: idPromemoriaVisita,
    quando: quando,
    titolo: titoloNotifica,
    testo: 'Domani alle $ora hai la visita con il tuo nutrizionista.',
  );
}

/// Giorni interi passati dall'ultimo check-in (o dal collegamento, se non
/// ne ha mai fatti) a [oggi].
int giorniSenzaCheckIn(DateTime riferimento, DateTime oggi) {
  final a = DateTime.utc(riferimento.year, riferimento.month, riferimento.day);
  final b = DateTime.utc(oggi.year, oggi.month, oggi.day);
  return b.difference(a).inDays;
}

/// `true` se il nutrizionista va avvisato (RF_GN_3): [giorniSenzaCheckIn]
/// almeno [soglia]. Stessa regola di `genera_avvisi_inattivita()`.
bool daAvvisareInattivita(
  DateTime? riferimento,
  DateTime oggi, {
  int soglia = giorniSenzaCheckInAvviso,
}) => riferimento != null && giorniSenzaCheckIn(riferimento, oggi) >= soglia;
