import '../modelli/check_in.dart';
import 'soglie.dart';

/// Indice di aderenza e semaforo (CLAUDE.md, regole 1 e 2; RAD §3.2, "Regola
/// di aderenza"; RF_GAD_1, UC_GAD_1). **Unica formula** dell'app: Oggi,
/// Storico, Andamento, dashboard, dettaglio paziente e aderenza per pasto
/// passano tutti da qui. I punti di ogni stato stanno in `StatoCheckIn`, le
/// soglie in `soglie.dart`.
///
/// Il file sta in `lib/domain/regole/` (come le altre regole) e non in
/// `lib/domain/aderenza.dart` come scriveva la scheda: vedi D51 in
/// `docs/decisioni-sviluppo.md`.

/// Indice di aderenza di un giorno: media dei punti dei pasti **previsti**.
/// Un pasto senza check-in vale 0; i pasti extra (RF_GD_6) non sono
/// check-in e non entrano mai nel calcolo.
///
/// [pastiPrevisti] sono gli id dei pasti del piano per quel giorno; dei
/// [checkIn] contano solo quelli di quei pasti (uno per pasto). Restituisce
/// `null` se il giorno non ha pasti previsti (nessun indice, non 0).
double? aderenzaGiorno(
  Iterable<String> pastiPrevisti,
  Iterable<CheckIn> checkIn,
) {
  final previsti = pastiPrevisti.toSet();
  if (previsti.isEmpty) return null;
  final puntiPerPasto = <String, double>{
    for (final c in checkIn)
      if (previsti.contains(c.pastoId)) c.pastoId: c.stato.punti,
  };
  final somma = puntiPerPasto.values.fold<double>(0, (a, b) => a + b);
  return somma / previsti.length;
}

/// Media di più indici giornalieri (per una settimana o un periodo); i giorni
/// senza indice (`null`, nessun pasto previsto) non contano. `null` se non
/// resta nessun giorno.
double? mediaAderenza(Iterable<double?> indici) {
  final validi = [for (final i in indici) ?i];
  if (validi.isEmpty) return null;
  return validi.reduce((a, b) => a + b) / validi.length;
}

/// Media degli ultimi [giorniSemaforo] giorni completi: [indici] sono quelli
/// di ieri, l'altro ieri e così via (ne contano al massimo i primi
/// [giorniSemaforo]). Con meno giorni di dati (piano iniziato da poco) è la
/// media dei giorni disponibili; senza nessun giorno `null`.
double? aderenzaMedia3Giorni(List<double?> indici) =>
    mediaAderenza(indici.take(giorniSemaforo));

/// Colore del semaforo (RF_GAD_1). Il colore non è mai l'unica
/// informazione: l'interfaccia mostra anche icona ed etichetta.
enum Semaforo {
  rosso('Rosso', 'Serve attenzione'),
  giallo('Giallo', 'Da seguire'),
  nessunDato('Nessun dato', 'Ancora nessun dato'),
  verde('Verde', 'Va bene');

  const Semaforo(this.etichetta, this.descrizione);

  final String etichetta;

  /// Testo breve accanto al pallino.
  final String descrizione;

  /// Ordine della dashboard: rossi prima, poi gialli, senza dati e verdi
  /// (è l'ordine dell'enum).
  int get priorita => index;
}

/// Tolleranza dei confronti con le soglie: una media che vale 0,8 "sulla
/// carta" (es. (1 + 0,75 + 0,65) / 3) in virgola mobile può uscire
/// 0,7999999… e diventerebbe gialla.
const double _tolleranza = 1e-9;

/// Semaforo di una media: verde ≥ [sogliaVerde], giallo ≥ [sogliaGiallo],
/// rosso sotto; `null` = nessun dato.
Semaforo semaforo(double? media) {
  if (media == null) return Semaforo.nessunDato;
  if (media + _tolleranza >= sogliaVerde) return Semaforo.verde;
  if (media + _tolleranza >= sogliaGiallo) return Semaforo.giallo;
  return Semaforo.rosso;
}

/// Semaforo di un paziente nella dashboard.
///
/// - [indici]: indici di ieri, l'altro ieri, ... (vedi [aderenzaMedia3Giorni]);
///   `null` per i giorni senza piano in vigore.
/// - Chi non ha **mai** fatto un check-in resta "nessun dato" per i primi
///   [giorniAttesaPrimoCheckIn] giorni del piano, poi i pasti non segnati
///   valgono 0 come per tutti. [DA CONFERMARE]
Semaforo semaforoPaziente({
  required List<double?> indici,
  required DateTime? ultimoCheckIn,
  required DateTime? inizioPiano,
  required DateTime oggi,
}) {
  if (inizioPiano == null) return Semaforo.nessunDato;
  if (ultimoCheckIn == null) {
    final o = DateTime(oggi.year, oggi.month, oggi.day);
    final i = DateTime(inizioPiano.year, inizioPiano.month, inizioPiano.day);
    // Differenza in giorni di calendario (arrotondata: ora legale).
    final giorni = (o.difference(i).inHours / 24).round();
    if (giorni < giorniAttesaPrimoCheckIn) return Semaforo.nessunDato;
  }
  return semaforo(aderenzaMedia3Giorni(indici));
}
