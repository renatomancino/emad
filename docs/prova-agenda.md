# Prova dell'agenda visite prima della demo

Cosa provare su un telefono Android (o emulatore) con Supabase vero. Tempo: circa 20 minuti. Requisiti `RF_GV_1`-`RF_GV_9`, `RF_GN_4`, `RF_GN_5`, `RNF_A_6`; casi d'uso `UC_GV_1`-`UC_GV_4`, scenari `SC_GV_1`-`SC_GV_4`. Decisioni in `docs/decisioni-sviluppo.md` (D59).

## 0. Database

Esegui nel SQL Editor `supabase/migrations/015_agenda.sql` (dopo 000-014), poi `supabase/tests/agenda.sql`: **73 righe OK**. Gli altri script (`rls.sql`: 50, `notifiche.sql`: 19, `commenti_letti.sql`...) devono restare uguali. Poi `supabase/seed.sql`: Giulia riceve lun-ven 9-13 (e mar/gio 15-19), Marco ha la finestra aperta, Paolo una visita prenotata, Sara una fissata.

## 1. Giro sul telefono (`docs/demo-dati.md`)

| # | Chi | Cosa fai | Atteso |
|---|---|---|---|
| 1 | Giulia | Profilo → Disponibilità; aggiungi una fascia al sabato 9-11, durata 30 min | Anteprima slot aggiornata; "Modificare gli orari non sposta le visite già fissate"; Salva → conferma |
| 2 | Giulia | Metti due fasce sovrapposte | Errore sotto i giorni, "Salva" disattivato |
| 3 | Giulia | Pazienti → Marco → Visite → Finestra di prenotazione → Modifica | Date di default (28 giorni dopo l'ultima visita, 14 giorni); Salva → "Finestra salvata" |
| 4 | Marco | Apri l'app | Avviso "Puoi prenotare la tua prossima visita" nella campanella; sezione Visite con gli slot per giorno |
| 5 | Marco | Tocca uno slot → Prenota | Confermata subito; "Prossima visita" con data, ora, Annulla/Sposta; la sezione di prenotazione sparisce (una sola visita futura) |
| 6 | Giulia | Calendario (settimana) | La visita di Marco compare "Prenotata dal paziente"; l'avviso è nella campanella e al tocco apre il Calendario |
| 7 | Giulia | Tocca uno slot libero → scegli Sara → Fissa | Visita "Fissata"; Sara riceve l'avviso. Con un paziente che ha già una visita futura propone di spostarla |
| 8 | Giulia + Marco | Con due telefoni (o due account) prendete lo stesso slot quasi insieme | Il secondo vede "Slot non più disponibile" e gli slot ricaricati; nessuna doppia visita |
| 9 | Giulia | Tocca una visita → Sposta o Annulla | Avviso al paziente; lo slot torna libero |
| 10 | Marco | Con una visita tra meno di 24 ore | Nessun Annulla/Sposta, messaggio "Contatta il tuo nutrizionista" |
| 11 | Marco | Con una visita oltre 24 ore: Sposta, poi Annulla | Nuovo slot nella sua finestra; l'avviso arriva a Giulia; lo slot torna libero |
| 12 | Giulia | Archivia Sara | Le sue visite future risultano annullate |
| 13 | Giulia | Calendario → vista Mese → tocca un giorno | Si apre la settimana di quel giorno; filtro per paziente funzionante |
| 14 | Entrambi | Rete spenta | Messaggio con "Riprova", senza perdere ciò che era inserito |

Il promemoria locale (24 ore prima) si prova con una visita fissata a domani e l'orologio del telefono avanzato (vedi `docs/notifiche.md`).

## 2. Senza telefono

`flutter run --dart-define=CENATO_RUOLO_FINTO=nutrizionista` (o `paziente`): agenda in memoria, stesse regole. Test automatici: `flutter test test/slot_test.dart test/visite_test.dart test/agenda_repository_test.dart test/agenda_nutrizionista_ui_test.dart test/agenda_paziente_ui_test.dart test/avvisi_visite_test.dart`.
