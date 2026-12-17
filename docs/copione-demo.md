# Copione della live demo

Scheda Trello: *[RM + MC] Prova generale della demo sul telefono* (fase 6). Durata obiettivo: **8–10 minuti**, su un telefono Android con l'APK di release (`docs/build-android.md`) e lo schermo proiettato.

Account (password `CenatoDemo2026!`, `docs/demo-dati.md`): **Giulia** (nutrizionista Pro), **Elena** (nutrizionista Free), **Marco** (paziente verde, può prenotare), **Sara** (gialla), **Paolo** (rosso).

> Consiglio: due telefoni (o telefono + emulatore), uno con Giulia e uno con Marco, evitano i logout durante la demo. Con un telefono solo, il copione indica quando cambiare account.

## 30 minuti prima (checklist)

- [ ] Progetto Supabase **attivo** (non in pausa): apri la dashboard del progetto e verifica che lo stato non sia "Paused". Se è in pausa: *Restore* e attendi qualche minuto (`docs/supabase.md`, sezione 6).
- [ ] **Riesegui `supabase/seed.sql`** nel SQL Editor. Le date sono relative a oggi; in fondo deve comparire il semaforo: Marco verde, Anna verde, Sara giallo, Paolo rosso.
- [ ] Telefono: carico > 80 %, modalità Non disturbare **spenta** per le notifiche dell'app, luminosità alta, rotazione bloccata in verticale, notifiche di altre app silenziate.
- [ ] App aperta una volta con **Giulia** e una con **Marco** (sessione già attiva: si salta il login).
- [ ] Rete: Wi-Fi dell'aula provato; **hotspot del secondo telefono** pronto come riserva.
- [ ] Piano B pronto (sotto): video registrato della demo sul portatile, e APK del giorno prima installato sul secondo telefono.
- [ ] Un CSV di esempio sul telefono (`assets/modello_piano.csv` compilato) se si mostra l'importazione.

## Copione cronometrato

| Minuto | Chi parla | Account | Cosa si fa | Requisiti mostrati |
|---|---|---|---|---|
| 0:00–0:45 | RM | — | Problema e idea: il paziente non conta calorie, fa solo il check-in del pasto; il nutrizionista vede a colpo d'occhio chi seguire. B2B2C: paga il nutrizionista. | — |
| 0:45–2:15 | MC | Giulia | **Dashboard**: semaforo verde/giallo/rosso (Marco, Sara, Paolo), filtro per stato, campanella con l'avviso di inattività di Paolo. Spiegare in una frase: media degli ultimi 3 giorni, soglie 0,8 e 0,4, indicatore di attenzione e non misura clinica. | RF_GAD_1, RF_GAD_2, RF_GI_6, RF_GN_3 |
| 2:15–3:15 | MC | Giulia | Apri **Sara**: aderenza per pasto (spuntino e cena deboli), storico; **commenta** la cena fuori piano. | RF_GAD_3, RF_GM_5, RF_GC_1 |
| 3:15–4:30 | RM | Giulia | **Editor del piano** di Marco: cerca "yogurt" (Open Food Facts, attribuzione ODbL), quantità rapida, alternativa, copia del giorno. Salva: nuova versione. | RF_GP_2, RF_GP_3, RF_GP_6, RF_GP_13, RF_GP_15, RF_GP_7 |
| 4:30–5:00 | RM | Giulia | **Calendario**: settimana con la visita di Sara (fissata) e di Paolo (prenotata), slot liberi tratteggiati. | RF_GV_2, RF_GV_6 |
| 5:00–6:45 | MC | **Marco** | **Oggi**: colazione già fatta; pranzo → *Seguito* con un tocco; cena → *Fuori piano* → "pizza" (3 tocchi). **Dieta**: piano e obiettivi. **Andamento**: grafico del peso, commento "Nuovo" di Giulia. | RF_GD_1, RF_GD_7, RNF_U_1, RF_GP_8, RF_GM_2, RF_GC_2 |
| 6:45–7:45 | MC | Marco | **Visite** → *Prenota*: scegli uno slot libero nella finestra → confermata subito. Prova a prenotarne un'altra: "Hai già una visita in programma". | RF_GV_8, RF_GV_9, RNF_A_6 |
| 7:45–8:15 | RM | Giulia | Campanella: "Un paziente ha prenotato una visita"; la visita compare nel calendario. | RF_GN_5, RF_GV_2 |
| 8:15–9:15 | RM | **Elena** | Piano **Free**: spazio sponsor statico; *Invita* → errore del limite con le due vie d'uscita (cambia piano o archivia). *Cambia piano* → Start, pagamento simulato → ora l'invito funziona. | RF_GAD_6, RF_GAD_7, RF_GAD_5, RF_GI_1 |
| 9:15–10:00 | RM + MC | — | Sicurezza in una frase: RLS su tutte le 24 tabelle, test 2 nutrizionisti × 4 pazienti, doppia prenotazione impedita nel database, dati in UE, consenso art. 9. Chiusura. | RNF_L_1, RNF_L_2, RNF_A_6 |

Se il tempo stringe, si tagliano in quest'ordine: editor del piano (resta solo la ricerca), calendario, cambio piano di Elena (resta l'errore del limite).

**Dopo la demo** il seed è "sporco" (pranzo di Marco registrato, visita prenotata, Elena su Start). Per una seconda esecuzione basta rieseguire `supabase/seed.sql`.

## Piano B

| Problema | Cosa si fa |
|---|---|
| Wi-Fi dell'aula assente o lento | Hotspot del secondo telefono (già associato). |
| Supabase non risponde (progetto in pausa o lento) | L'app mostra "Riprova" senza chiudersi: dirlo come pregio (RNF_A_2). Poi passare al **video** della demo registrato. |
| Login impossibile | Secondo telefono con la sessione già aperta. |
| Open Food Facts lento | Cercare un alimento già in cache (es. "Mandorle") oppure dai **Recenti**: la ricerca locale non dipende dal servizio esterno. |
| Il telefono si blocca o si scarica | Secondo telefono o emulatore sul portatile con lo stesso APK. |
| Dati del semaforo strani | Rieseguire il seed (2 minuti) mentre l'altro presenta le slide. |

## Domande probabili del docente

| Domanda | Risposta breve |
|---|---|
| Come impedite che due pazienti prenotino lo stesso slot? | Nel database: vincolo di esclusione `visite_slot_unico` sugli intervalli e controllo dello slot nella funzione `prenota_visita`. Se due richieste arrivano insieme, vince la prima e la seconda riceve "Lo slot non è più disponibile". Provato in `agenda.sql`. |
| Il nutrizionista può vedere i pazienti di un collega? | No: Row Level Security su ogni tabella; il test `rls.sql` prova letture e scritture incrociate con 2 nutrizionisti e 4 pazienti, più l'utente anonimo. |
| Il limite del piano si aggira chiamando l'API direttamente? | No: il limite è controllato nel database (`crea_invito`, `accetta_invito`, `riattiva_paziente`), non solo nell'interfaccia. |
| Perché il semaforo usa 3 giorni e quelle soglie? | Sono valori da validare con nutrizionisti veri; sono costanti in un solo punto (`lib/domain/regole/soglie.dart`). È un indicatore di attenzione per il triage, non una misura clinica. |
| Perché il paziente non registra calorie e grammi? | Scelta di prodotto: il check-in a quattro stati costa pochi secondi e quindi si fa davvero; i numeri li gestisce il professionista nel piano. |
| Dove stanno i dati e come gestite il GDPR? | Supabase in regione UE (Irlanda); consenso esplicito ai dati sanitari alla registrazione (art. 9), cancellazione dell'account su richiesta, nessuna pubblicità né uso dei dati. |
| Le notifiche come funzionano? | Promemoria come notifiche locali programmate dall'app; gli avvisi del server (commenti, visite, inattività) sono letti all'apertura. Niente push remote nell'MVP (scelta documentata in `docs/notifiche.md`). |
| E iOS? | Il codice è Flutter e quindi lo stesso; la build iOS richiede un Mac, che non abbiamo: non la promettiamo. |
| Il pagamento è vero? | No, è simulato e marcato come tale nel database; limiti e cambio piano invece sono reali. |
| Perché le visite si segnano "svolte" all'apertura e non con un job? | Il piano gratuito di Supabase non ha job pianificati: la funzione si chiama all'apertura del calendario. Il risultato per l'utente è lo stesso. |

## Promesso / mostrato / da correggere

Da compilare durante la prova generale sul telefono. "Promesso" = cosa dicono RAD, slide e pitch.

| Promesso (documento) | Mostrato in demo? | Da correggere |
|---|---|---|
| Check-in a quattro stati, pasto extra che non conta | ☐ | |
| Semaforo verde/giallo/rosso sugli ultimi 3 giorni | ☐ | |
| Piano con ricerca Open Food Facts, alternative, copia giorno | ☐ | |
| Scansione barcode | ☐ (solo se c'è tempo: è implementata) | |
| Importazione CSV con anteprima ed errori | ☐ (non nel copione: domanda possibile) | |
| Commenti e lettura dei commenti | ☐ | |
| Agenda: disponibilità, finestra, prenotazione, annullamento 24 h | ☐ | |
| Limite del piano Free e cambio piano simulato | ☐ | |
| Spazio sponsor statico nel Free | ☐ | |
| Promemoria dei pasti e della visita | ☐ (dipende dall'orario: mostrare la schermata Promemoria) | |
| Archiviazione e scollegamento | ☐ (non nel copione: Luca archiviato come esempio) | |
| Eliminazione dell'account | ☐ (non mostrarla sugli account demo) | |
