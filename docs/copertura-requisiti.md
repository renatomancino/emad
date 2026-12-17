# Copertura dei requisiti funzionali (MVP)

Scheda Trello: *[RM + MC] Rifiniture UI/UX: stati vuoti, errori e caricamenti* (fase 5). Una riga per ogni requisito di priorità **A** o **M** di `docs/rad/04-requisiti-funzionali.md`: dove sta nel codice, quale test automatico lo prova e come si mostra nella live demo. I requisiti **B** non si implementano (CLAUDE.md, "Ambito dell'MVP").

Aggiornato al 17/12/2026, ramo `claude/admiring-hypatia-9dpf2t`.

## Riepilogo

| | Totale | Fatti | Parziali | Non fatti |
|---|---|---|---|---|
| Priorità A | 48 | 48 | 0 | 0 |
| Priorità M | 17 | 17 | 0 | 0 |
| Priorità B | 5 | — | — | 5 (fuori ambito) |

- **Fatto** significa: schermata + logica + tabelle e policy, con almeno un test automatico (Dart o SQL) che passa. La colonna "Test" cita i file in `test/` (Dart) e in `supabase/tests/` (SQL).
- Le prove su Supabase sono state rieseguite sul progetto del gruppo il 17/12/2026 dopo aver applicato le migrazioni 010–015: `rls.sql` 50/50 + 25/25, `agenda.sql` 73/73, `abbonamento.sql` 18/18 (dettagli in `docs/test-rls.md`).
- **Limiti onesti**: notifiche, fotocamera (barcode) e installazione dell'APK si provano solo sul **telefono**. Lo stesso vale per i tempi percepiti (RNF_P_*). Vedi `docs/prova-telefono.md`. Le funzioni rinviabili (barcode, sponsor, quantità rapide) sono **tutte implementate**: non c'è nulla da togliere dai documenti.
- **Account demo**: password `CenatoDemo2026!`, elenco in `docs/demo-dati.md`. I nomi Giulia, Elena, Marco, Sara, Paolo e Luca nella colonna "Prova in demo" sono quegli account.

## Requisiti A e M

| ID | Pr. | Requisito | Dove (file principali) | Test automatici | Stato | Prova in demo |
|---|---|---|---|---|---|---|
| RF_GA_1 | A | Registrazione | registrazione_page.dart, 000_profili.sql, 004_account_inviti.sql | auth_test.dart, account_inviti.sql, schema_vincoli.sql | Fatto | Registrazione di un nuovo paziente da link d'invito (dominio non example.com) |
| RF_GA_2 | A | Accesso | accesso_page.dart | auth_test.dart | Fatto | Accesso con giulia@example.com; riapertura dell'app senza nuovo login |
| RF_GA_3 | A | Logout | profilo_page.dart, supabase_auth_repository.dart | auth_test.dart (logout) | Fatto | Profilo → Esci |
| RF_GA_4 | M | Recupero password | recupero_password_page.dart | auth_test.dart (recupero password) | Fatto · dipende dall'invio email di Supabase | Accesso → "Password dimenticata?" (serve una casella email vera) |
| RF_GA_5 | A | Modifica profilo | dati_profilo.dart, profilo_page.dart, profilo_repository.dart | profilo_test.dart | Fatto | Profilo → modifica nome |
| RF_GA_6 | A | Consenso al trattamento dati | informativa.dart, registrazione_page.dart, 000_profili.sql, 004_account_inviti.sql | account_inviti.sql, schema_vincoli.sql | Fatto | Registrazione: casella del consenso obbligatoria, informativa |
| RF_GA_7 | M | Eliminazione account | elimina_account_page.dart, profilo_repository.dart, 005_elimina_account.sql | profilo_test.dart, elimina_account.sql | Fatto | Profilo → Elimina account (su un account di prova, non sui demo) |
| RF_GP_16 | A | Obiettivi nutrizionali | calcoli_piano.dart, dieta_finta.dart, dieta_page.dart, obiettivi.dart, 001_schema.sql | dieta_test.dart, obiettivi_test.dart, piano_test.dart | Fatto | Giulia → Marco → obiettivi 2000 kcal; Marco → Dieta |
| RF_GM_1 | A | Registrazione peso | andamento.dart, andamento_page.dart, check_in_finti.dart, misura_peso.dart, 001_schema.sql, 002_rls.sql | andamento_test.dart, supabase_check_in_test.dart | Fatto | Marco → Andamento → Registra peso |
| RF_GM_2 | A | Grafico di andamento | andamento.dart, andamento_page.dart, check_in_repository.dart, grafici_andamento.dart, 001_schema.sql | andamento_test.dart | Fatto | Marco → Andamento: grafico peso 84,0 → 81,2 kg |
| RF_GN_5 | A | Avvisi sulle visite | agenda_repository.dart, aggiorna_notifiche.dart, notifiche_page.dart, 015_agenda.sql | agenda.sql, agenda_repository_test.dart, avvisi_visite_test.dart | Fatto | Prenotazione di Marco → campanella di Giulia |
| RF_GI_1 | A | Creazione invito | invito_page.dart, pazienti_page.dart, limiti_piano.dart, 002_rls.sql | pazienti_test.dart, rls.sql | Fatto | Giulia → Pazienti → Invita (codice e link) |
| RF_GI_3 | A | Elenco pazienti | pazienti_page.dart | pazienti_test.dart | Fatto | Giulia → Pazienti |
| RF_GI_4 | A | Archiviazione | archiviazione_dialog.dart, dettaglio_paziente_page.dart, 001_schema.sql, 002_rls.sql | dettaglio_paziente_test.dart, rls.sql | Fatto | Giulia → paziente → Archivia; Luca archiviato con storico |
| RF_GI_5 | M | Riattivazione | dettaglio_paziente_page.dart, limiti_piano.dart, 002_rls.sql | abbonamento.sql, rls.sql | Fatto | Giulia → Luca → Riattiva |
| RF_GI_6 | A | Stati e filtro | dashboard.dart, paziente.dart, pazienti_page.dart, 011_dashboard_pazienti.sql | dashboard_test.dart | Fatto | Filtro Attivi/Invitati/Archiviati in Pazienti |
| RF_GI_8 | M | Revoca invito | pazienti_page.dart, 001_schema.sql, 002_rls.sql | abbonamento.sql, pazienti_test.dart | Fatto | Giulia → invito "Chiara" (GIULIA26) → Revoca |
| RF_GP_1 | A | Creazione piano | piani_repository.dart, piano_alimentare.dart, piano_editor_page.dart, 001_schema.sql, 008_salva_piano.sql | piano_salva.sql | Fatto | Giulia → paziente → Piano → nuovo piano |
| RF_GP_2 | A | Composizione del pasto | calcoli_piano.dart, piani_repository.dart, piano_alimentare.dart, piano_editor_page.dart, 001_schema.sql, 008_salva_piano.sql | piano_salva.sql, piano_test.dart | Fatto | Editor: aggiungi alimento e quantità, totali kcal/macro |
| RF_GP_3 | A | Ricerca alimento | alimenti_cache.dart, alimenti_repository.dart, alimento.dart, 001_schema.sql, 006_alimenti_nutrizionista.sql | alimenti_visibilita.sql | Fatto | Editor → cerca "yogurt" (Open Food Facts + cache) |
| RF_GP_4 | M | Scansione barcode | aggiungi_alimento_page.dart, alimenti_repository.dart, alimento_personalizzato_page.dart, codice_barre.dart, 001_schema.sql, 009_codice_barre_personalizzati.sql | alimenti_cache_supabase_http_test.dart, codice_barre.sql, codice_barre_test.dart | Fatto · rinviabile per primo (CLAUDE.md) | Editor → Scansiona codice a barre (solo telefono con fotocamera) |
| RF_GP_5 | M | Alimento personalizzato | alimenti_repository.dart, alimento.dart, alimento_personalizzato_page.dart, validazione_alimento.dart, 001_schema.sql, 007_alimenti_visibilita.sql | alimenti_repository_test.dart, alimenti_visibilita.sql, codice_barre.sql | Fatto | Editor → alimento personalizzato |
| RF_GP_6 | A | Alternative equivalenti | alternative_page.dart, piani_repository.dart, piano_alimentare.dart, piano_editor_page.dart, 001_schema.sql | modelli_alternative.sql, piano_strumenti_test.dart | Fatto | Editor → voce → Alternative |
| RF_GP_7 | A | Modifica piano | piani_repository.dart, piano_alimentare.dart, piano_editor_page.dart, storico_versioni_page.dart, 001_schema.sql, 002_rls.sql | piano_salva.sql, piano_test.dart | Fatto | Modifica piano → nuova versione; storico versioni |
| RF_GP_9 | A | Piani modello e pasti salvati | modelli_repository.dart, modelli_sheet.dart, modello_piano.dart, piano_alimentare.dart, 001_schema.sql | modelli_alternative.sql, piano_strumenti_test.dart | Fatto | Editor → Salva come modello / Usa modello |
| RF_GP_10 | A | Modello CSV scaricabile | dipendenze.dart, file_csv.dart, importa_piano_page.dart | csv_piano_parser_test.dart, importa_piano_ui_test.dart | Fatto | Importa → Scarica modello CSV |
| RF_GP_11 | A | Importazione da CSV | alimenti_repository.dart, csv_piano_parser.dart, dipendenze.dart, file_csv.dart, 001_schema.sql | csv_piano_parser_test.dart, importa_piano_ui_test.dart, importazione_piano_test.dart | Fatto | Importa → scegli CSV → anteprima ed errori |
| RF_GP_13 | A | Copia del giorno | copia_giorno_sheet.dart, piano_alimentare.dart, piano_editor_page.dart, 001_schema.sql | piano_strumenti_test.dart | Fatto | Editor → Copia giorno |
| RF_GP_14 | M | Alimenti recenti e preferiti | alimenti_cache.dart, alimenti_repository.dart, 006_alimenti_nutrizionista.sql | alimenti_nutrizionista.sql, alimenti_repository_test.dart, piano_strumenti_test.dart | Fatto | Editor → ricerca: Recenti e Preferiti |
| RF_GP_15 | M | Quantità rapide | calcoli_piano.dart, piano_editor_page.dart, quantita_sheet.dart | piano_strumenti_test.dart | Fatto · rinviabile | Editor → quantità rapide |
| RF_GM_5 | A | Aderenza per pasto | aderenza_per_pasto.dart, aderenza_per_pasto_view.dart, dettaglio_paziente_page.dart, soglie.dart | aderenza_per_pasto_test.dart | Fatto | Giulia → Marco → aderenza per pasto |
| RF_GN_3 | M | Notifica al NUT | aggiorna_notifiche.dart, dashboard_finta.dart, notifiche.dart, notifiche_page.dart, 014_notifiche.sql | dashboard_test.dart, notifiche.sql, notifiche_test.dart | Fatto | Campanella di Giulia: Paolo senza check-in da 3 giorni |
| RF_GC_1 | A | Commento al check-in | commenti.dart, commenti_repository.dart, commento_sheet.dart, dettaglio_paziente_page.dart, 001_schema.sql, 012_commenti.sql | commenti.sql, commenti_test.dart | Fatto | Giulia → Sara → check-in → Commenta |
| RF_GV_1 | A | Fissare una visita | agenda_repository.dart, calendario_page.dart, visite.dart, 001_schema.sql, 015_agenda.sql | agenda.sql, agenda_nutrizionista_ui_test.dart, agenda_repository_test.dart | Fatto | Calendario → Fissa visita |
| RF_GV_2 | A | Calendario | calendario_page.dart, agenda_repository.dart | agenda_nutrizionista_ui_test.dart | Fatto | Calendario settimana/mese, filtro paziente |
| RF_GV_3 | A | Prossima e ultima visita | agenda_repository.dart, dettaglio_paziente_page.dart, scheda_visite.dart, visite.dart | dettaglio_paziente_test.dart, visite_test.dart | Fatto | Dettaglio paziente: prossima e ultima visita |
| RF_GV_4 | A | Modifica e annullamento | agenda_repository.dart, calendario_page.dart, visita_sheet.dart | agenda.sql, agenda_repository_test.dart | Fatto | Calendario → visita → Sposta / Annulla |
| RF_GV_6 | A | Disponibilità settimanale | agenda_repository.dart, disponibilita_page.dart, slot.dart, visita.dart, 001_schema.sql, 015_agenda.sql | agenda.sql, agenda_nutrizionista_ui_test.dart, slot_test.dart | Fatto | Profilo → Disponibilità (fasce e durata) |
| RF_GV_7 | A | Finestra di prenotazione | agenda_repository.dart, dettaglio_paziente_page.dart, finestra_prenotazione_card.dart, visita.dart, 001_schema.sql, 015_agenda.sql | agenda.sql, agenda_nutrizionista_ui_test.dart, agenda_repository_test.dart | Fatto | Dettaglio paziente → Visite → finestra di prenotazione |
| RF_GAD_1 | A | Calcolo aderenza | aderenza.dart, dashboard.dart, pazienti_page.dart, pazienti_repository.dart, 001_schema.sql, 011_dashboard_pazienti.sql | dashboard.sql, dashboard_test.dart | Fatto | Dashboard: indice sugli ultimi 3 giorni |
| RF_GAD_2 | A | Dashboard con semaforo | dashboard.dart, pazienti_page.dart, pazienti_repository.dart, tema.dart, 011_dashboard_pazienti.sql | dashboard.sql, dashboard_test.dart | Fatto | Dashboard di Giulia: verde Marco, giallo Sara, rosso Paolo |
| RF_GAD_3 | A | Dettaglio paziente | dettaglio_paziente_page.dart, storico_page.dart | dettaglio_paziente_test.dart | Fatto | Giulia → Marco: dettaglio, storico, peso |
| RF_GAD_4 | A | Piano di abbonamento e limiti | abbonamento_view.dart, limiti_piano.dart, piano.dart, 001_schema.sql, 002_rls.sql | limiti_piano_test.dart | Fatto | Profilo → Abbonamento: piano e posti |
| RF_GAD_5 | M | Cambio piano simulato | abbonamento_view.dart, pazienti_repository.dart, piano.dart, 001_schema.sql, 003_abbonamento.sql | abbonamento.sql, limiti_piano_test.dart | Fatto | Profilo → Abbonamento → Cambia piano (pagamento simulato) |
| RF_GAD_6 | M | Spazio sponsor | pazienti_page.dart, sponsor_card.dart | pazienti_test.dart | Fatto · rinviabile | Dashboard di Elena (Free): spazio sponsor statico |
| RF_GAD_7 | A | Errore al limite del piano | errore_limite_dialog.dart, limiti_piano.dart, pazienti_repository.dart, 002_rls.sql, 003_abbonamento.sql | abbonamento.sql, dialoghi_test.dart, limiti_piano_test.dart | Fatto | Elena → Invita → errore del limite Free con le due vie d'uscita |
| RF_GI_2 | A | Accettazione invito | collegamento_page.dart, collegamento_repository.dart, 002_rls.sql, 004_account_inviti.sql | auth_test.dart, account_inviti.sql, rls.sql | Fatto | Nuovo paziente → codice → conferma nutrizionista → Attivo |
| RF_GI_7 | M | Scollegamento da parte del paziente | profilo_page.dart, collegamento_repository.dart, 002_rls.sql | profilo_test.dart, rls.sql | Fatto | Paziente → Profilo → Scollegati |
| RF_GP_8 | A | Consultazione piano | dieta_page.dart, pasto_card.dart | dieta_test.dart | Fatto | Marco → Dieta |
| RF_GD_1 | A | Check-in del pasto | check_in.dart, check_in_repository.dart, oggi_page.dart, 001_schema.sql | check_in_test.dart | Fatto | Marco → Oggi → pranzo → Seguito |
| RF_GD_2 | A | Scelta dell'alternativa | check_in.dart, check_in_sheet.dart, piani_repository.dart, 001_schema.sql | check_in_test.dart, modelli_alternative.sql | Fatto | Marco → Oggi → Alternativa → scelta |
| RF_GD_3 | A | Correzione del check-in | check_in.dart, oggi_page.dart, 002_rls.sql | check_in_test.dart, rls.sql, supabase_check_in_test.dart | Fatto | Marco → Oggi → ieri → correggi |
| RF_GD_4 | A | Riepilogo giornaliero | check_in_repository.dart, oggi_page.dart | check_in_test.dart | Fatto | Marco → Oggi: riepilogo della giornata |
| RF_GD_6 | M | Pasto extra | aderenza.dart, check_in_finti.dart, check_in_repository.dart, etichette_pasto.dart, 001_schema.sql, 010_pasti_extra_tipo.sql | pasti_extra.sql, pasto_extra_test.dart | Fatto | Marco → Oggi → Pasto extra |
| RF_GD_7 | M | Etichette rapide per Fuori piano | check_in.dart, check_in.dart, check_in_sheet.dart, etichette_pasto.dart, 001_schema.sql | pasti_extra.sql, pasto_extra_test.dart | Fatto | Fuori piano → etichetta "pizza" |
| RF_GD_8 | M | Storico dei check-in | check_in_finti.dart, check_in_repository.dart, storico.dart, storico_page.dart | lettura_commenti_test.dart, storico_test.dart | Fatto | Marco → Andamento → Storico |
| RF_GM_4 | A | Riepilogo dell'andamento | andamento.dart, andamento_page.dart, check_in_repository.dart, storico.dart, 013_commenti_letti.sql | andamento_test.dart, lettura_commenti_test.dart | Fatto | Marco → Andamento: riepilogo e commenti |
| RF_GN_1 | A | Promemoria check-in | notifica.dart, notifiche.dart, promemoria_page.dart, 001_schema.sql, 014_notifiche.sql | notifiche_test.dart | Fatto · notifica locale (D: niente push remote) | Promemoria dei pasti (notifica locale, telefono) |
| RF_GN_2 | M | Impostazione promemoria | notifica.dart, notifiche.dart, notifiche_repository.dart, promemoria_page.dart, 001_schema.sql | notifiche_test.dart | Fatto | Profilo → Promemoria: interruttori per pasto |
| RF_GN_4 | A | Promemoria visita | notifiche.dart, notifiche_repository.dart, paziente_shell.dart, promemoria_page.dart, 014_notifiche.sql, 015_agenda.sql | avvisi_visite_test.dart, notifiche_test.dart | Fatto · notifica locale | Promemoria il giorno prima della visita (telefono) |
| RF_GN_6 | M | Notifica di commento e di nuovo piano | commenti_repository.dart, commenti_repository_finto.dart, notifica.dart, notifiche_repository.dart, 012_commenti.sql, 014_notifiche.sql | commenti.sql, commenti_test.dart, notifiche.sql | Fatto | Commento di Giulia → campanella di Sara |
| RF_GC_2 | A | Lettura commenti | commenti_page.dart, commenti_repository.dart, commento_view.dart, paziente_shell.dart, 001_schema.sql, 013_commenti_letti.sql | commenti_letti.sql, lettura_commenti_test.dart | Fatto | Marco → Andamento: commento "Nuovo" |
| RF_GV_5 | A | Visita visibile al paziente | agenda_repository.dart, visite_page.dart | agenda_paziente_ui_test.dart | Fatto | Sara → Visite: visita fissata |
| RF_GV_8 | A | Prenotazione da parte del paziente | agenda_repository.dart, slot.dart, visita.dart, visite_page.dart, 001_schema.sql, 002_rls.sql | agenda.sql, agenda_paziente_ui_test.dart, agenda_repository_test.dart | Fatto | Marco → Visite → Prenota → slot → conferma |
| RF_GV_9 | A | Annullamento da parte del paziente | agenda_repository.dart, visite.dart, visite_page.dart, 001_schema.sql, 002_rls.sql | agenda.sql, agenda_paziente_ui_test.dart, agenda_repository_test.dart | Fatto | Marco → Visite → Annulla; oltre 24 h bloccato |

## Requisiti B (non implementati per scelta)

| ID | Requisito | Nota |
|---|---|---|
| RF_GA_8 | Esportazione dei dati | Priorità B. La cancellazione dell'account (RF_GA_7) è invece fatta |
| RF_GP_12 | Importazione da .xlsx | Priorità B: si importa solo il CSV (RF_GP_11); un file .xlsx è rifiutato con un messaggio che chiede di salvarlo come CSV |
| RF_GM_3 | Misure aggiuntive | Priorità B: solo il peso |
| RF_GV_10 | Giorni non disponibili | Priorità B: si gestiscono con la disponibilità settimanale e con lo spostamento delle visite |
| RF_GD_5 | Foto del pasto | Priorità B |

## Rifiniture verificate (scheda fase 5)

| Controllo | Esito |
|---|---|
| `TODO`, `FIXME`, "aggancio" nel codice (`lib/`, `test/`, `supabase/`) | nessuno rimasto. Gli unici due `TODO` erano commenti del modello Flutter in `android/app/build.gradle.kts`: sostituiti con la scelta presa (firma di debug per la demo, vedi `docs/build-android.md`) |
| Nome dell'app sul telefono | era `cenato`, ora **Cenato** (`AndroidManifest.xml`) |
| Caricamento, stato vuoto, errore con "Riprova" senza perdere l'input | coperti dai test di ogni schermata (per esempio `auth_test.dart` "rete assente: Riprova e poi si entra", `agenda_paziente_ui_test.dart`, `importa_piano_ui_test.dart`) |
| Aree di tocco ≥ 48 dp, testo al 200%, stato non affidato solo al colore (RNF_U_3) | test di `componenti_test.dart`, `comuni_test.dart`, `pazienti_test.dart`, `dieta_test.dart`; il semaforo ha anche testo e icona. Da ricontrollare a occhio sul telefono con il carattere al massimo (checklist in `docs/verifica-rnf.md`) |
| Check-in in al massimo 3 tap (RNF_U_1) | gli stati sono già sulla scheda del pasto in Oggi: Seguito e Saltato 1 tap, Alternativa 2 (stato + scelta), Fuori piano 3 (stato + etichetta + Salva). Test: `check_in_test.dart` (SC_GD_1 "Seguito con un tocco") |
| Analisi statica e test | vedi `docs/verifica-rnf.md` (RNF_S_2, RNF_S_3) |
