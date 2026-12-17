# Verifica dei requisiti non funzionali

Scheda Trello: *[RM + MC] Verifica dei requisiti non funzionali* (fase 5). Una riga per ogni requisito di `docs/rad/05-requisiti-non-funzionali.md`, con il metodo, l'esito e la prova.

Aggiornato al 17/12/2026. Legenda dell'esito:
- **OK**: misurato o provato, con l'evidenza indicata.
- **Da provare sul telefono**: dipende dal dispositivo e va misurato da Mario o Renato con la checklist in fondo.
- **Parziale**: provato in parte; la colonna dice cosa manca.

Regola seguita: non si scrive "OK" per ciò che non è stato misurato, e non si cambiano i requisiti per far tornare i conti.

## Usabilità (U)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_U_1 | Check-in in al massimo 3 tap | Conteggio dei tocchi nel flusso e test di widget | OK | Seguito e Saltato 1 tap, Alternativa 2, Fuori piano 3; `test/check_in_test.dart` (SC_GD_1 "Seguito con un tocco"), `lib/presentation/paziente/check_in_sheet.dart` |
| RNF_U_2 | Interfaccia in italiano | Testi in `lib/core/costanti/testi.dart` e nelle schermate; test che cercano i testi italiani | OK | Tutti i test di widget trovano i testi in italiano |
| RNF_U_3 | Accessibilità di base (contrasto, testo ridimensionabile, tocco ≥ 48 dp) | Test di widget su dimensioni e scala del testo; semaforo con testo e icona oltre al colore | Parziale | Test in `componenti_test.dart`, `comuni_test.dart`, `pazienti_test.dart`, `dieta_test.dart`. **Da provare sul telefono**: carattere di sistema al massimo e TalkBack (checklist) |
| RNF_U_4 | Onboarding del paziente in al massimo 3 schermate | Flusso invito → registrazione (con consenso) → conferma nutrizionista | OK | `test/auth_test.dart`, `lib/presentation/auth/registrazione_page.dart` (RNF_U_4) |
| RNF_U_5 | Editor del piano usabile da smartphone (copia giorno, modelli, recenti, quantità rapide) | Funzioni presenti e provate | OK | `test/piano_strumenti_test.dart`; RF_GP_9, 13, 14, 15 in `docs/copertura-requisiti.md` |
| RNF_U_6 | Paziente in 4 sezioni raggiungibili con un tocco | Barra inferiore Oggi, Dieta, Andamento, Visite | OK | `lib/presentation/paziente/paziente_shell.dart`, `test/navigazione_test.dart` |

## Affidabilità (A)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_A_1 | Check-in registrato solo dopo la conferma del back-end; errore con "Riprova" | Test con repository che fallisce | OK | `test/check_in_test.dart`, `lib/presentation/paziente/oggi_page.dart` |
| RNF_A_2 | Errori di rete e del servizio alimenti con messaggi chiari, senza chiusura | Test con rete assente ("Riprova") nelle schermate | OK | per esempio `auth_test.dart` "rete assente: Riprova e poi si entra", `agenda_paziente_ui_test.dart`, `prova-alimenti.md` |
| RNF_A_3 | Backup del database [DA CONFERMARE] | Funzione del provider | Parziale | Piano gratuito di Supabase: nessun backup giornaliero scaricabile. Mitigazione per la demo: `supabase/seed.sql` ricrea tutti i dati demo in un colpo (verificato il 17/12/2026, con le migrazioni fino a 015) e le migrazioni ricreano lo schema |
| RNF_A_4 | Password mai in chiaro | Gestione delegata a Supabase Auth (bcrypt) | OK | Nessuna tabella dell'app contiene password; il seed usa `crypt(..., gen_salt('bf'))` |
| RNF_A_5 | Importazione CSV: nessun dato creato se ci sono errori bloccanti | Test del parser e dell'interfaccia | OK | `test/csv_piano_parser_test.dart`, `test/importa_piano_ui_test.dart`, `test/importazione_piano_test.dart` |
| RNF_A_6 | Due pazienti non prenotano lo stesso slot (controllo nel back-end) | Vincolo di esclusione `visite_slot_unico` + `privato.verifica_slot`; test SQL sul progetto | OK | `supabase/tests/agenda.sql` (73/73 sul progetto, 17/12/2026): "Secondo paziente sullo stesso slot: non più disponibile" (CN003); `rls.sql` n. 41 |

## Prestazioni (P)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_P_1 | Avvio in meno di 3 s su telefono di fascia media | Cronometro dall'icona alla prima schermata utile, APK release | Da provare sul telefono | Checklist sotto |
| RNF_P_2 | Dashboard con 30 pazienti in meno di 2 s in 4G | 1) Tempo lato database con 30 pazienti, 10 giorni di check-in (`supabase/tests/prestazioni_dashboard.sql`). 2) Tempo percepito sul telefono | Parziale: **database OK**, rete da provare | Progetto Supabase (eu-west-1), 17/12/2026: 5 chiamate a `dashboard_pazienti()` con 30 pazienti, **363–375 ms**. Postgres 16 locale: 95–101 ms. La dashboard è **una sola chiamata** (011): in 4G si aggiunge circa un giro di rete. Sul telefono va misurato con l'account di prova a 30 pazienti (vedi sotto) |
| RNF_P_3 | Ricerca alimenti in meno di 2 s | Cronometro sulla ricerca in Open Food Facts; la cache `alimenti` risponde prima | Da provare sul telefono | `docs/prova-alimenti.md`; la ricerca locale (recenti, preferiti, cache) non dipende da Open Food Facts |
| RNF_P_4 | Anteprima CSV di un piano settimanale in meno di 5 s [DA CONFERMARE] | Test dell'anteprima con il modello settimanale | Parziale | Il parsing del modello (`assets/modello_piano.csv`) avviene nei test in pochi millisecondi (`importa_piano_ui_test.dart`); il tempo sul telefono (selezione file + ricerca degli alimenti) va cronometrato |

## Supportabilità (S)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_S_1 | Codice a livelli e commentato | Struttura `lib/presentation`, `lib/domain`, `lib/data` | OK | CLAUDE.md, "Struttura del repository" |
| RNF_S_2 | Analisi statica senza errori | `flutter analyze` sul ramo di lavoro | OK | `No issues found!` (17/12/2026) |
| RNF_S_3 | Test automatici su aderenza, limiti dei piani e policy | `flutter test` + test SQL | OK | `flutter test`: **681 su 681** (17/12/2026). Dart: `aderenza_*_test.dart`, `dashboard_test.dart`, `limiti_piano_test.dart`; SQL sul progetto: `rls.sql`, `agenda.sql`, `abbonamento.sql` (`docs/test-rls.md`). Corretto un test che dipendeva dalla data reale (`notifiche_test.dart`, "testo generico") e falliva da fine novembre: il codice dell'app non è cambiato |

## Implementazione (I)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_I_1 | Flutter/Dart, una sola codebase | — | OK | `pubspec.yaml` |
| RNF_I_2 | Back-end cloud relazionale con autenticazione (Supabase, UE) | — | OK | Progetto Supabase, Postgres 17 |
| RNF_I_3 | Repository Git condiviso con revisione del codice | Storia Git | OK | Commit di Renato e Mario sul repository comune; lavoro su rami |
| RNF_I_4 | Dati in una regione UE | Impostazioni del progetto | OK | Regione `eu-west-1` (Irlanda), letta dal progetto il 17/12/2026 |
| RNF_I_5 | Chiavi fuori dal repository (`.env` ignorato, `.env.example` senza chiavi) | `git check-ignore`, ricerca di segreti in tutta la storia | OK | `.env` ignorato (`.gitignore:52`); nessun JWT, `service_role`, `sb_secret_`, chiave privata, keystore o `.env` in nessuno dei commit (17/12/2026). L'app rifiuta una chiave `service_role` messa per errore in `.env` (`lib/core/config/env.dart`) |
| RNF_I_6 | Progetto Supabase riattivato e provato prima della demo | — | OK il 17/12/2026 | Il progetto era in avvio ("COMING_UP") ed è stato riattivato. **Da ripetere** il giorno prima della demo (`docs/copione-demo.md`, "30 minuti prima") |

## Interoperabilità (IN)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_IN_1 | Open Food Facts con `User-Agent`, limiti rispettati, cache con `fonte` | Lettura del client e test | OK | `lib/data/open_food_facts/open_food_facts_client.dart`, `test/alimenti_cache_supabase_http_test.dart`, tabella `alimenti.fonte` |
| RNF_IN_2 | Notifiche push [DA CONFERMARE] | Scelta documentata | OK, con scelta | Niente push remote nell'MVP: promemoria come notifiche locali programmate; gli avvisi del server sono righe di `notifiche` mostrate all'apertura (`docs/notifiche.md`) |
| RNF_IN_3 | Fotocamera per il barcode, con richiesta del permesso | Manifest e richiesta al momento della scansione | Parziale | `AndroidManifest.xml` (CAMERA, `required=false`); **da provare sul telefono** |
| RNF_IN_4 | Formato CSV documentato dal modello scaricabile | — | OK | `assets/modello_piano.csv`, `docs/formato-csv.md` |

## Portabilità e consegna (PA)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_PA_1 | APK Android installabile; iOS solo con macOS | `flutter build apk --release` | Parziale | `flutter build apk --release` riuscito il 17/12/2026 (79,3 MB, nome "Cenato", permessi controllati), ma con il `.env` di esempio: l'APK per la demo va costruito con il `.env` vero e installato sul telefono (`docs/build-android.md`). iOS **non** promesso: nessun Mac a disposizione |
| RNF_PA_2 | Consegna .zip con codice, RAD, BMC, Business Case, pitch | — | Da fare alla consegna | Non è un compito del codice |

## Legali (L)

| ID | Requisito | Metodo | Esito | Evidenza |
|---|---|---|---|---|
| RNF_L_1 | Consenso esplicito al trattamento dei dati sanitari | Registrazione senza consenso rifiutata nel database | OK | `schema_vincoli.sql`, `account_inviti.sql`; `lib/core/costanti/informativa.dart` |
| RNF_L_2 | Ognuno accede solo ai propri dati | RLS su tutte le 24 tabelle; matrice 2 NUT × 4 PAZ + anonimo | OK | `docs/test-rls.md`, fase 6 |
| RNF_L_3 | Cancellazione dei dati, minimizzazione, nessuna vendita | RPC `elimina_account` e test | OK | `supabase/tests/elimina_account.sql` (17/17, 23/11/2026), `test/profilo_test.dart` |
| RNF_L_4 | Avviso "non sostituisce il professionista" | Testo in app | OK | `lib/core/costanti/informativa.dart` |
| RNF_L_5 | Attribuzione ODbL di Open Food Facts | Testo nella ricerca e nella scansione | OK | `lib/presentation/nutrizionista/alimenti/ricerca_alimento.dart`, `scansione_codice_page.dart` |
| RNF_L_6 | Sponsor statico solo nella dashboard Free, senza tracciamento | Codice del widget, nessuna libreria pubblicitaria | OK | `lib/presentation/nutrizionista/sponsor_card.dart`, `pubspec.yaml` senza SDK pubblicitari; `test/pazienti_test.dart` |
| RNF_L_7 | Nessun pagamento reale | Cambio piano simulato | OK | `abbonamenti.pagamento_simulato` vincolato a `true`; `abbonamento.sql` 18/18 sul progetto |

## Come misurare sul telefono (per Mario e Renato)

Preparazione:
1. Installa l'APK di release (`docs/build-android.md`) su un telefono Android di fascia media; annota il modello.
2. Il giorno della prova riesegui `supabase/seed.sql` nel SQL Editor (i dati hanno date relative a oggi).
3. Rete: una misura in Wi-Fi e una in **4G** (Wi-Fi spento).

Account con 30 pazienti per RNF_P_2: il seed ne ha 4. Per la misura sul telefono:
1. Esegui `supabase/tests/prestazioni_dashboard.sql` **togliendo** il `rollback` finale e il `raise exception`. Crea un nutrizionista con 30 pazienti senza password.
2. Imposta la password di `nut.p2@prestazioni.local` dalla dashboard di Supabase (Authentication → Users).
3. Accedi con quell'account e cronometra la dashboard.
4. Alla fine elimina i dati di prova. Il modo più semplice: entra nell'app con `nut.p2@prestazioni.local` e usa Profilo → Elimina account (RF_GA_7), poi cancella gli utenti `paz*@prestazioni.local` da Authentication → Users.

Altrimenti basta il tempo lato database sopra più il tempo di Giulia (4 pazienti) sul telefono: la chiamata è una sola, quindi il tempo di rete non cresce con il numero di pazienti.

Checklist (da compilare):

| Prova | Wi-Fi | 4G | Telefono | Chi | Esito |
|---|---|---|---|---|---|
| RNF_P_1 avvio a freddo (3 misure) | ___ s | ___ s | | | ☐ < 3 s |
| RNF_P_2 dashboard di Giulia (3 misure) | ___ s | ___ s | | | ☐ < 2 s |
| RNF_P_2 dashboard con 30 pazienti | ___ s | ___ s | | | ☐ < 2 s |
| RNF_P_3 ricerca "yogurt" su Open Food Facts | ___ s | ___ s | | | ☐ < 2 s |
| RNF_P_4 anteprima del modello CSV | ___ s | — | | | ☐ < 5 s |
| RNF_U_3 carattere di sistema al massimo: niente testo tagliato in Oggi, Dieta, Pazienti, Visite | | | | | ☐ |
| RNF_U_3 TalkBack: legge stato del pasto e colore del semaforo | | | | | ☐ |
| RNF_IN_3 scansione barcode: chiede il permesso; se negato resta la ricerca | | | | | ☐ |
| RF_GN_1 / RF_GN_4 promemoria locale ricevuto a schermo spento | | | | | ☐ |
