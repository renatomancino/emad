/// Soglie e costanti del semaforo e dell'aderenza (CLAUDE.md, regola 2;
/// RF_GAD_1, RF_GM_5). **Unico punto** in cui si cambiano: l'interfaccia le
/// legge da qui e non ne ha copie.
///
/// [DA VALIDARE] Valori della proposta del RAD, da confermare con un
/// nutrizionista: il semaforo è un indicatore di attenzione per il triage,
/// non una misura clinica.
library;

/// Media a 3 giorni da cui il semaforo è verde (compresa).
const double sogliaVerde = 0.8;

/// Media a 3 giorni da cui il semaforo è giallo (compresa); sotto è rosso.
const double sogliaGiallo = 0.4;

/// Giorni completi su cui si calcola la media del semaforo: ieri e i due
/// giorni prima (oggi è ancora in corso e abbasserebbe la media).
const int giorniSemaforo = 3;

/// [DA CONFERMARE] Paziente che non ha ancora mai fatto un check-in: per i
/// primi giorni del piano il semaforo è grigio ("nessun dato"); da questo
/// numero di giorni in poi i pasti non segnati valgono 0 e diventa rosso.
const int giorniAttesaPrimoCheckIn = 3;

/// [DA CONFERMARE] Aderenza per pasto (RF_GM_5): check-in minimi in una
/// cella (tipo di pasto × giorno della settimana) per mostrarne la
/// percentuale; sotto si legge "Dati insufficienti".
const int minimoCheckInPerCella = 5;
