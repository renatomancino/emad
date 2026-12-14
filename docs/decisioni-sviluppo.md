# Decisioni di sviluppo

Scelte prese durante l'implementazione che il RAD non fissa. Non modificano i requisiti: li completano. Se una di queste va in contrasto con il RAD, prevale il RAD e la scelta va rivista. Il registro delle decisioni di progetto resta `docs/registro-decisioni.md`.

## Fase 1 · Account, inviti e profilo

### D1 · Eliminazione dell'account (UC_GA_5, RF_GA_7, GDPR art. 17)

Scelte confermate da Renato Mancino.

| Chi elimina | Cosa succede |
|---|---|
| **Paziente** | Si cancellano account, profilo, piano, obiettivi, check-in, pasti extra, peso, commenti, finestre e visite. Nell'elenco del nutrizionista resta una sola riga **"Account eliminato"**, archiviata, senza alcun dato personale. |
| **Nutrizionista** | Si cancellano il suo account, i piani, gli inviti, le visite, i commenti, le disponibilità **e tutti i dati dei suoi pazienti**. Gli account dei pazienti restano, scollegati: possono accettare l'invito di un altro nutrizionista. |

Motivazioni:

- La regola 3 di `CLAUDE.md` ("i pazienti non si eliminano, si archiviano") riguarda l'uso normale. La cancellazione **su richiesta** (regola 6) è un diritto dell'interessato e prevale.
- Il guscio anonimo tiene vero il conteggio del piano **Free** ("1 paziente a vita", regola 4): se chi elimina liberasse il posto, il limite si aggirerebbe creando e cancellando account. Il guscio non contiene dati personali (nome, altezza, obiettivo e data di nascita sono azzerati).
- Per il nutrizionista, i dati dei pazienti sono trattati per suo conto: senza di lui non c'è più titolare del trattamento, quindi si cancellano. Il paziente resta con il proprio account e può continuare con un altro nutrizionista.
- Nella schermata l'utente vede le conseguenze nel suo ruolo e deve scrivere `ELIMINA` per confermare.

Implementazione: `public.elimina_account()` (migrazione `005_elimina_account.sql`), `security definer`, agisce **solo** su chi la chiama. La cancellazione di un paziente collegato è normalmente vietata da un trigger: la funzione la consente con il parametro di transazione `cenato.consenti_reset`, valido solo dentro la funzione. Test: `supabase/tests/elimina_account.sql`.

### D2 · Il codice di invito si controlla prima di registrarsi (UC_GI_2, RF_GI_3)

La funzione `verifica_invito(codice)` è eseguibile anche da utenti **non autenticati** e restituisce solo nome del nutrizionista e scadenza. Così nella registrazione il paziente vede il nome del nutrizionista che lo ha invitato prima di creare l'account, e un codice sbagliato, scaduto, usato o revocato dà un messaggio distinto (CN010 … CN013) invece di far registrare un utente che poi non può collegarsi.

Non espone alcun dato del paziente invitato né l'elenco dei codici: serve conoscere il codice (8 caratteri casuali) e c'è la scadenza. Il controllo del limite del piano resta nel database, in `accetta_invito` (regola 5).

Il codice scelto in registrazione viene salvato nei metadati dell'utente (`codice_invito`) e **accettato in automatico al primo accesso confermato**: con la conferma email attiva il paziente registra l'account dal telefono, conferma dalla posta e trova già il collegamento fatto. Dopo il collegamento il campo si cancella.

### D3 · Consenso GDPR imposto dal database (RF_GA_1, art. 9)

Il consenso al trattamento dei dati sanitari non è solo una casella dell'app: il trigger di registrazione (`crea_profilo_da_auth`) **rifiuta** la creazione dell'utente senza `consenso_dati = true`, e salva data (`consenso_dati_il`) e versione (`versione_informativa`). La versione corrente è la costante `Informativa.versione` (`lib/core/costanti/informativa.dart`).

Il testo dell'informativa è una **bozza** per l'MVP e va rivisto da una persona competente prima di un uso reale.

### D4 · Registrazione con "Confirm email" attivo

Con la conferma email attiva (`docs/supabase.md`) `signUp` non restituisce una sessione: l'app mostra la schermata "Controlla la tua email" invece di entrare. Per un'email già registrata Supabase non dà errore (per non rivelare chi è iscritto), ma restituisce un utente senza `identities`: l'app lo riconosce e mostra "Esiste già un account con questa email.".

Il servizio email integrato di Supabase ha un limite orario di invii (errore 429): se si presenta in prova, basta attendere o usare un indirizzo con `+alias`. Per la demo si usano gli account già confermati di `docs/demo-dati.md`.

### D5 · Deep link per conferma email e nuova password (UC_GA_4)

L'app registra lo schema `it.unisa.cenato://login-callback` (`AndroidManifest.xml`) e lo passa a Supabase come `emailRedirectTo` / `redirectTo`. L'indirizzo va aggiunto ai **Redirect URLs** del progetto Supabase (`docs/supabase.md`). Quando arriva l'evento `passwordRecovery` il router porta alla schermata "Nuova password" e non lascia uscire finché non si salva.

### D6 · Password

Minimo 8 caratteri, con almeno una lettera e una cifra (`Validazione.password`). Il minimo di 8 è impostato anche in Supabase; la regola lettera + cifra vale solo nell'app. Messaggi di errore generici all'accesso ("email o password non corrette"), senza dire quale dei due è sbagliato.

### D7 · Primo accesso del nutrizionista e paziente non collegato

- Il nutrizionista che accede per la prima volta passa dalla schermata **Disponibilità** (UC_GV_3, "Più tardi" la salta): senza orari i pazienti non potrebbero prenotare.
- Il paziente non ancora collegato vede solo l'inserimento del codice invito, il profilo e l'eliminazione dell'account; il resto dell'app è bloccato dal router finché non è collegato. Dopo lo scollegamento (UC_GI_5) torna a quella schermata.

### D8 · Profilo

Il nutrizionista modifica nome e titolo; il paziente nome, altezza, data di nascita e obiettivo (dati usati dalle altre sezioni). Il ruolo e l'email non si cambiano: il ruolo è immutabile per trigger (`docs/supabase.md`).

## Fase 2 · Ricerca alimenti (Open Food Facts) con cache

Scheda Trello: *Ricerca alimenti (Open Food Facts) con cache* (UC_GP_3, UC_GP_2, RF_GP_3, RF_GP_5, RF_GP_14, RNF_IN_1, RNF_P_3, RNF_L_5). Decisioni 1–5 del 25/11/2026 confermate da Mario Celzo ("ok proposte").

### D9 · Alimenti con dati incompleti non finiscono in cache

Lo schema obbliga kcal e macro (`NOT NULL` in `alimenti`). Un risultato di Open Food Facts senza tutti i valori si **mostra con "Dati incompleti"**, non si può scegliere e non si salva; l'app propone **"Completa a mano"**, che apre il modulo dell'alimento personalizzato con il nome già scritto. Così la cache contiene solo alimenti completi ("non salvare in cache come completi", ticket). Valori fuori scala (kcal oltre 900, macro oltre 100 g su 100 g) contano come mancanti; se le kcal mancano o sono assurde si ricavano dai kJ (1 kcal = 4,184 kJ). Caso vero trovato: un pane con 1289 kcal e 950 kJ.

### D10 · Prima la cache, poi online

La ricerca guarda prima la cache (`alimenti`, per nome); con **almeno 5 risultati** non chiama Open Food Facts e offre "Cerca anche online". Con meno di 5 li completa con i risultati online, senza duplicati (stesso codice a barre, o stesso nome e marca). Si salva in cache **solo l'alimento scelto**. Se il servizio non risponde si mostrano i risultati della cache e lo si dice, senza bloccare nulla (UC_GP_3, flusso 2.2). Se il servizio è **lento**, i risultati della cache si vedono subito (barra di avanzamento accesa) e quelli online si aggiungono appena arrivano; una risposta di una ricerca superata dal testo nuovo non compare.

### D11 · Rispetto di Open Food Facts

- `User-Agent: Cenato/1.0 (Cenato)`: come contatto, il nome dell'app (scelta di Mario).
- Una richiesta per volta, timeout di 4 s; le ricerche in coda superate da una più nuova non partono e non pesano sul limite, attesa di 400 ms dopo l'ultima lettera, pagina di 20 prodotti, solo i campi necessari.
- **Al massimo 8 ricerche al minuto** (Open Food Facts ne accetta circa 10 per indirizzo): oltre, si usa la cache senza chiamare il servizio.
- Ricerca solo di prodotti **venduti in Italia** (`countries = italy`, `lc=it`) e ordinati per pertinenza: i risultati di "pane" non sono più crocchette "panate" e prodotti spagnoli. Il filtro è nel client perché la ricerca di Open Food Facts guarda anche gli ingredienti.
- Attribuzione "Dati: Open Food Facts (ODbL)" sempre visibile nella ricerca, con link (`url_launcher`; sul manifest Android la query per `https`).

### D12 · Recenti e preferiti (RF_GP_14)

Tabella `alimenti_nutrizionista` (migrazione `006`): una riga per nutrizionista e alimento con `preferito` e `ultimo_uso`; RLS sulle sole righe proprie. Si segna l'uso quando l'alimento viene scelto, creato o quando se ne tocca la stella.

### D13 · Dove si prova senza l'editor del piano

L'editor non esiste ancora. Finché non c'è, la ricerca si raggiunge dal **profilo del nutrizionista → "Alimenti"** (`/nutrizionista/profilo/alimenti`) con il widget `RicercaAlimento`, che l'editor riuserà.

### D14 · Struttura dei file

Il ticket indica `lib/data/open_food_facts_client.dart` e `lib/data/alimenti_repository.dart`. Si è seguita la struttura a livelli del repository: interfacce e modello in `domain/`, client in `data/open_food_facts/` (cartella già prevista), logica in `data/alimenti_repository.dart`, cache su Supabase in `data/supabase/`, versioni finte in `data/finto/`.

### D15 · Chi vede e chi modifica gli alimenti (migrazione 007)

Scelta di Mario Celzo ("completamente d'accordo"). Prima (002) ogni utente autenticato leggeva ogni alimento e **qualsiasi nutrizionista poteva modificare i valori degli alimenti di Open Food Facts**, cioè di una cache condivisa. Ora:

- **Open Food Facts:** li legge chiunque sia autenticato (dati pubblici ODbL); nessun client li modifica, l'app li inserisce soltanto.
- **Personalizzati:** li vede e li modifica solo chi li ha creato. Il **paziente** li vede solo se compaiono, come voce o come alternativa, in un piano che può leggere (gli servono per la sezione Dieta); una bozza non conta.
- **Senza proprietario** (`creato_da` nullo, i dati di prova del seed): restano leggibili da tutti, così la demo non cambia.
- Inserimenti: un alimento di Open Food Facts con `creato_da` nullo (o proprio); uno personalizzato solo a proprio nome.

Prove in `supabase/tests/alimenti_visibilita.sql`: 23 controlli, con le vecchie policy 7 falliscono.

### Tempi misurati (25/11/2026, dal container di sviluppo, `dart run tool/misura_ricerca.dart`)

| Ricerca | Esito | Tempo |
|---|---|---|
| "pane" | 10 risultati | 1318 ms |
| "latte" | 10 risultati | 1392 ms |
| "mela" | 10 risultati | 1241 ms |
| codice a barre (Nutella) | trovato | 581–647 ms |
| "pasta", "riso" e altre, a raffica | **503** di Open Food Facts | 500–740 ms |

I tempi sono quelli del solo client verso Open Food Facts (non comprendono l'attesa di 400 ms né le due letture su Supabase). Quando risponde, la ricerca per nome sta **sotto i 2 secondi** (RNF_P_3), ma da questo indirizzo il servizio rifiuta molte richieste con 503 (limite di ricerche o sovraccarico): è il caso "servizio non disponibile" e l'app ripiega sulla cache. **Da ripetere dal PC di Mario e da telefono**: `dart run tool/misura_ricerca.dart`.


## Obiettivi nutrizionali (UC_GP_6, RF_GP_16, SC_GP_4)

### D16 · Limiti dei valori e tolleranza (costanti in `lib/domain/regole/obiettivi.dart`)

| Costante | Valore | Note |
|---|---|---|
| `kcalMin` / `kcalMax` | 800 / 6000 | Il database accetta già 500–6000 (`obiettivi_kcal_check`): l'app è più prudente, come chiede la scheda. |
| `macroMaxG` | 1000 g | Soglia di plausibilità per ogni macronutriente; i macro devono essere > 0 e con un decimale (colonna `numeric(5,1)`). |
| `tolleranzaKcal` | 10 % | Scarto tra le kcal indicate e quelle dei macro (4/4/9 kcal per grammo) oltre il quale compare un **avviso non bloccante**. **[DA CONFERMARE]** con i nutrizionisti. |

Con i valori di SC_GP_4 (110 g P, 230 g C, 65 g G) i macro danno 1945 kcal contro 2000 indicate: scarto 2,75 %, nessun avviso.

### D17 · Storico e "nessuna modifica"

Ogni salvataggio inserisce una **nuova riga** in `obiettivi` (`data_inizio` = oggi); l'obiettivo corrente è l'ultima per `data_inizio` e, a parità, per `creato_il`. Se i valori inviati sono identici a quelli correnti non si crea una riga (si avvisa "Nessuna modifica"), per non gonfiare lo storico. Modificare gli obiettivi **non tocca i piani già assegnati**: cambia solo lo scostamento che l'editor calcolerà.

### D18 · Dove si raggiungono

Il dettaglio paziente non esiste ancora (scheda di Fase 3). Finché non c'è, "Obiettivi nutrizionali" è il primo pulsante nel pannello che si apre toccando un paziente **Attivo** (`/nutrizionista/pazienti/:id/obiettivi`). Per i pazienti archiviati il pulsante non c'è: gli obiettivi restano nello storico, ma non si modificano.

### Per le schede successive

- **Editor del piano (RM):** usare `ObiettiviRepository.corrente(pazienteId)` o `osserva(pazienteId)` (stream che riemette dopo ogni salvataggio). Se è `null`, invitare a impostarli senza bloccare l'editor.
- **Sezione Dieta (MC):** la stessa interfaccia vale per il paziente, perché la policy `obiettivi_select` gli consente di leggere i propri; serve però l'`id` della sua riga in `pazienti` (non l'id utente). Se non è già esposto dal repository del collegamento, aggiungerlo lì.

## Editor del piano (UC_GP_1, UC_GP_2, RF_GP_1, RF_GP_2, RF_GP_7, RF_GP_15, RF_GP_16)

### D19 · Salvataggio con una RPC transazionale (migrazione 008)

Le policy RLS (002) permettono di scrivere giorni, pasti e voci **solo su una versione in `bozza`**, e per assegnarla bisogna scambiare la versione `corrente`. Fatto dall'app sarebbero decine di chiamate: se la rete cade a metà, il paziente potrebbe restare senza piano. Per questo `salva_piano(paziente, data_inizio, struttura)` fa tutto in una transazione: controlla che il chiamante sia il nutrizionista di un paziente **attivo**, valida la struttura, crea la versione n+1, **ricalcola kcal e macro di ogni voce dai valori per 100 g** (l'app non può falsarli), porta la precedente a `superato` e la nuova a `corrente`. Le versioni vecchie restano e i check-in restano legati ai loro pasti. L'app non usa mai lo stato `bozza` per l'editor (la bozza serve all'importazione CSV, scheda di Mario).

Codici di errore nuovi: CN020 paziente non tuo o non attivo · CN021 struttura non valida · CN022 pasto senza alimenti · CN023 alimento non disponibile · CN024 quantità non valida.

### D20 · Costanti dell'editor (`lib/domain/regole/calcoli_piano.dart`)

| Costante | Valore | Decisione |
|---|---|---|
| `tolleranzaScostamento` | 10 % | **Confermata come ipotesi di lavoro.** Il registro delle decisioni (domande aperte, punto 13) indica 10% e il RAD (UC_GP_6, flusso 3.3) usa lo stesso 10% [DA CONFERMARE] per la coerenza kcal/macro; il README del RAD chiede di tenere questi valori come costanti. Oltre lo scarto il totale è "fuori obiettivo" (giallo, mai rosso: non è un giudizio clinico). Resta da validare con un nutrizionista, ma si cambia in un solo punto. |
| `quantitaRapideG` | 50, 100, 150, 200 | RF_GP_15 ("es. 50, 100, 150 g"): aggiunto 200 g, perché è la quantità di SC_GP_1 (200 ml di latte). |
| `quantitaMaxG` | 5000 g | **Deroga annotata.** Il RAD chiede solo "quantità maggiore di zero" (UC_GP_2, flusso 4.1) e non fissa un massimo. Il tetto è una guardia tecnica contro i refusi (200 digitato come 20000), non un requisito: nessun alimento di un piano reale si avvicina a 5 kg per voce. Il database accetta fino a 10000 g (`salva_piano`). Da segnalare a chi cura i documenti, perché il RAD non lo cita. |

Kcal e macro di una voce sono **arrotondati a un decimale** come `round(…, 1)` del database, così i totali mostrati prima di salvare coincidono con quelli salvati.

### D21 · Modifica = nuova versione; alternative conservate

Aprendo l'editor su un paziente con un piano in uso, si parte da quel piano e il salvataggio crea la **versione successiva** (mostrata nell'editor: "Versione N · dal …", con data di inizio modificabile). Le **alternative** (RF_GP_6) non si modificano ancora (scheda successiva) ma si **conservano**: passano nella nuova versione e si leggono nell'editor, così modificare un piano del seed non le perde. Lo storico (icona orologio) mostra le versioni e permette di **consultare, non ripristinare** una vecchia versione.

### D22 · Cosa blocca il salvataggio, cosa no

Bloccano: piano senza giorni, giorno senza pasti, pasto senza alimenti (UC_GP_1, flusso 8.1): l'avviso elenca i primi 4 problemi e riassume gli altri ("…e altri N"). **Non bloccano**: obiettivi mancanti (banner con "Imposta obiettivi") e totali fuori obiettivo. Uscendo con modifiche non salvate si chiede conferma.

### D23 · Dove si raggiunge e cosa riusare

Come per gli obiettivi, finché non c'è il dettaglio paziente (Fase 3) il pulsante **Piano alimentare** è nel pannello di un paziente Attivo (`/nutrizionista/pazienti/:id/piano`). Per le altre schede:

- **Sezione Dieta (MC):** `PianiRepository.corrente(pazienteId)` (con l'id della riga in `pazienti`, come per gli obiettivi) e il widget `PianoSolaLettura(piano, obiettivi)` in `lib/presentation/nutrizionista/piano/`, già pronto per giorni, totali, scostamento, voci e alternative.
- **Alternative / copia giorno / modelli (RM):** `PianoAlimentare` ha già `aggiungiGiorno`, `aggiungiPasto`, `aggiungiVoce`…; la RPC accetta già le alternative.
- **Notifiche:** il punto di aggancio per "nuovo piano" è in fondo a `salva_piano` (commento `>>> Aggancio notifica`) e in `PianiRepository.salva`.
- **Importazione CSV (MC):** costruisce un `PianoAlimentare` e lo passa a `PianiRepository.salva`.

## Alternative, giorno tipo con copia, pasti salvati e modelli (RF_GP_6, RF_GP_9, RF_GP_13–15; UC_GP_1, UC_GP_2; SD_1)

Nessuna migrazione nuova: `alternative` e `modelli_piano` esistevano già con le loro RLS, e `salva_piano` (008) accettava già le alternative.

### D24 · Alternative: per voce, solo alimenti, confronto con l'originale

Lo schema le lega alla **voce** (`alternative.voce_id`), non al pasto: ogni voce ha zero o più alternative, e **si scelgono alimenti** (con quantità), mai testo libero. Dal piano, sotto ogni voce c'è "Aggiungi alternativa" / "Alternative (N)" che apre una pagina con l'originale, le alternative ammesse e, per ognuna, il confronto in kcal ("+52 kcal rispetto all'originale"). L'app rifiuta di aggiungere come alternativa l'alimento della voce stessa o uno già presente (non è un vincolo del database). Le alternative **non entrano nei totali** del pasto.

Per il check-in (SD_1) il repository espone `PianiRepository.alternativePerPasto(pastoId)`: le alternative ammesse di un pasto, ognuna con la voce che sostituisce. **`AlternativaAmmessa.id` è il valore di `check_in.alternativa_id`** e il database rifiuta già (23514) un'alternativa che non è tra quelle del pasto. Ogni nuova versione del piano ha **id nuovi** (anche per pasti e voci): i check-in vecchi restano legati alla versione su cui sono stati fatti.

### D25 · Copia del giorno

"Copia lunedì su…" (menu dei giorni) apre l'elenco degli altri giorni con una casella ciascuno e "Tutti gli altri giorni"; ogni giorno dice se è nuovo, vuoto o ha già dei pasti. La copia è **profonda** (pasti, voci, alternative, orari, con chiavi nuove): modificare il giorno copiato non tocca l'originale. I giorni che mancano nel piano vengono creati. **La conferma "Sostituire i pasti?" si chiede solo se la destinazione ha degli alimenti**: un giorno con soli pasti vuoti non perde nulla e non conta come "ha già pasti" (UC_GP_1, passo 6).

### D26 · Pasti salvati e piani modello: copie con istantanea degli alimenti

Un modello vive in `modelli_piano` (solo del nutrizionista proprietario, RLS già provata) con la struttura in JSON. **Gli alimenti sono salvati per intero** (id, nome e valori per 100 g): il modello si apre senza interrogare la cache e **non cambia mai** se il piano di origine cambia. Usarlo inserisce un'altra copia (chiavi nuove). Conseguenze accettate:

- se un alimento personalizzato venisse modificato dopo, l'anteprima del modello userebbe i valori vecchi; al salvataggio del piano `salva_piano` ricalcola da quelli attuali (l'app oggi non ha una modifica degli alimenti);
- se un alimento non fosse più disponibile, `salva_piano` rifiuta il piano con CN023 e il messaggio lo dice.

Nome del modello: 1–120 caratteri (come il vincolo della tabella). Eliminare un modello non tocca i piani creati con esso. Un piano si salva come modello solo se è completo (senza pasti vuoti). "Parti da un piano modello" è nella schermata di un piano nuovo.

### D27 · Avvisi sopra i fogli

Uno snackbar ancora visibile può coprire il pulsante di un foglio che si apre subito dopo (successo davvero nel test: "Lunedì copiato…" sopra "Copia"). I fogli dell'editor (quantità, copia del giorno, modelli) chiudono gli avvisi aperti prima di mostrarsi.

### Per le altre schede

- **Oggi / check-in (MC):** `alternativePerPasto(pastoId)` dà le uniche scelte del check-in "Alternativa"; salva `AlternativaAmmessa.id` in `check_in.alternativa_id`.
- **Sezione Dieta (MC):** `PianoSolaLettura` mostra già le alternative di ogni voce.
- **`Dipendenze` ha il nuovo campo `modelli`** (richiesto): chi la costruisce a mano deve passarlo. `AlternativaPiano` ha ora un `id` facoltativo.


## Scansione barcode (RF_GP_4, UC_GP_3, SC_GP_2, SD_2, RNF_IN_3)

Scheda Trello: *Scansione barcode*. Funzione **non rinviata**: è nell'MVP e non c'è da avvisare chi cura i documenti. Schermate in `docs/scansione-barcode/` (`flusso-scansione.png` le riassume); checklist per il telefono in `docs/prova-scansione.md`.

### D28 · Codice a barre unico per fonte e per nutrizionista (migrazione 009)

`alimenti.codice_barre` era unico in tutta la tabella (001). Con la scansione, un prodotto che Open Food Facts non conosce si inserisce a mano come **personalizzato con il codice letto** (SC_GP_2, passo 5), e i personalizzati sono privati (D15): se Giulia ha già inserito il codice X, Elena non lo vede e, inserendolo anche lei, avrebbe ricevuto un errore di unicità che le rivela un dato altrui e la blocca. La 009 sostituisce il vincolo con due indici unici parziali: **unico tra gli alimenti di Open Food Facts** (la cache condivisa non si duplica) e **unico per nutrizionista tra i personalizzati**. Un personalizzato e uno di Open Food Facts possono avere lo stesso codice (il prodotto arriva su Open Food Facts dopo); la scansione preferisce **il personalizzato proprio**, perché il nutrizionista lo ha inserito apposta.

Provata su PostgreSQL 16 locale con lo schema `auth` simulato: `supabase/tests/codice_barre.sql` dà **12 OK** (prima della 009 i casi 5, 9 e 10 falliscono, come atteso); `rls.sql` 50, `alimenti_nutrizionista.sql` 21, `alimenti_visibilita.sql` 23, `piano_salva.sql` 37, `modelli_alternative.sql` 32, `schema_vincoli.sql` 16, tutti OK. La 009 si riesegue senza errori. Il **27/11/2026** la 009 è stata **applicata sul Supabase del gruppo** (SQL Editor): lì `codice_barre.sql` dà 12 OK e il Security Advisor non mostra avvisi nuovi su `alimenti`. Senza la 009 l'app funziona lo stesso, ma due nutrizionisti non possono inserire a mano lo stesso prodotto sconosciuto.

### D29 · Prima la cache, poi Open Food Facts; si salva solo ciò che si aggiunge

`AlimentiRepository.perCodiceBarre(codice)` guarda prima la cache (`alimenti`, per codice, con la RLS): se c'è, **Open Food Facts non si chiama**. Altrimenti chiama `/api/v2/product/{codice}`. Esiti: trovato, incompleto (D9: niente cache, si propone "Inserisci a mano" con nome e valori noti già scritti), non trovato (UC_GP_3, flusso 2.1) e servizio non disponibile (flusso 2.2: "Riprova" senza riscansionare, oppure inserimento a mano). Come per la ricerca per nome (D10), l'alimento va in cache con fonte e codice **solo quando si tocca "Aggiungi al pasto"**, poi passa alla quantità come prima (SD_2).

Il codice letto si **normalizza** (`lib/domain/regole/codice_barre.dart`): EAN-13 ed EAN-8 restano come sono; UPC-A diventa EAN-13 con lo 0 davanti, come lo salva Open Food Facts; UPC-E si espande in UPC-A. Una lettura con la cifra di controllo sbagliata si scarta e si continua a inquadrare. Il codice salvato è quello normalizzato, anche se Open Food Facts risponde in un'altra forma: così la scansione successiva lo trova in cache.

### D30 · Permesso della fotocamera senza pacchetti in più

La scheda vieta pacchetti diversi da `mobile_scanner`, che chiede il permesso da solo quando avvia la fotocamera ma non dice prima se c'è già. Per spiegare il permesso **solo quando serve** (RNF_IN_3) e aprire le impostazioni se è stato negato (UC_GP_3, flusso 1.1), `MainActivity.kt` espone un piccolo canale `it.unisa.cenato/fotocamera` con `permessoConcesso` e `apriImpostazioni`. Flusso: permesso già dato → anteprima subito; altrimenti spiegazione → "Consenti fotocamera" → dialogo di Android; se negato, schermata con **"Cerca per nome"** (principale), "Apri impostazioni" e il percorso scritto. Tornando dalle impostazioni con il permesso dato, la fotocamera riparte da sola. Nel manifest: permesso `CAMERA` e `android.hardware.camera` **non obbligatoria** (l'app si installa anche senza fotocamera; resta la ricerca per nome).

### D31 · Letture, fotocamera chiusa, torcia, demo

- **Letture ripetute:** `DetectionSpeed.noDuplicates` di `mobile_scanner`, più un filtro (`FiltroLetture`, 3 s) sullo stesso codice. Alla prima lettura valida l'anteprima **esce dall'albero dei widget**, quindi la fotocamera si chiude subito (e si chiude uscendo dalla schermata). Si sospende anche quando l'app va in secondo piano.
- **Feedback:** vibrazione breve (`HapticFeedback`, nessun pacchetto) e "Cerco il codice…".
- **Torcia:** pulsante in alto a destra, solo se il telefono ce l'ha.
- **Ingresso:** icona nel campo di "Aggiungi alimento" (editor del piano e alternative; dalle alternative il pulsante si chiama "Usa come alternativa"). "Cerca per nome" torna al campo con il cursore. Il profilo → "Alimenti" non ha la scansione: lì non c'è un pasto a cui aggiungere.
- **Fotocamera simulata:** con `--dart-define=CENATO_RUOLO_FINTO=nutrizionista` (demo senza Supabase, browser, emulatore) l'anteprima è sostituita da pulsanti che "leggono" un codice del catalogo finto (trovato, incompleto, sconosciuto) o negano il permesso. **Nell'app vera non compare**: dipende da una costante di compilazione. I codici del catalogo finto ora hanno la cifra di controllo valida.
- **Colori:** il fondo nero e il bianco della fotocamera sono nel tema (`fotocamera`, `sullaFotocamera`), come vuole `tema_test.dart`.

### Per le altre schede

- **Importazione CSV (MC):** per abbinare righe con un codice a barre si può usare `AlimentiRepository.perCodiceBarre` (prima la cache, poi Open Food Facts).
- `AlimentiRepository.creaPersonalizzato` accetta ora `codiceBarre`; `AlimentiCache` ha `perCodiceBarre`; un doppione dello stesso codice tra i propri personalizzati dà `ErroreOperazione` con codice `codice_barre_esistente`.


## Sezione Dieta del paziente (UC_GP_4, RF_GP_8, RF_GP_16, RNF_U_3, RNF_U_6)

Scheda Trello: *[MC] Sezione Dieta del paziente (piano e obiettivi)*. Nessuna migrazione: le policy di lettura c'erano già (vedi D36). Checklist per il telefono in `docs/prova-dieta.md`. Scelte fatte di notte senza poter chiedere: **da rivedere con Mario**.

### D32 · Testo dello stato vuoto e obiettivi senza piano

UC_GP_4, flusso 2.1, scrive *"il tuo nutrizionista non ha ancora assegnato un piano"*; la scheda chiede *"Il tuo nutrizionista sta preparando il piano"*. Si usa il **testo della scheda**, più recente e meno brusco, con sotto "Quando il piano sarà pronto lo troverai qui… Tira verso il basso per controllare". Se mancando il piano gli obiettivi ci sono già (UC_GP_6 viene prima di UC_GP_1), **la card degli obiettivi resta visibile** sopra lo stato vuoto, perché RF_GP_16 li vuole visibili al paziente. Se mancano anche gli obiettivi, la card dice "Il tuo nutrizionista non ha ancora impostato gli obiettivi." Da allineare nel RAD (passo 2.1) se il testo della scheda va bene.

### D33 · Quale riga di `pazienti`: `CollegamentoRepository.mioPazienteId()`

Come chiedevano D18 e D23, piani e obiettivi si leggono con l'**id della riga in `pazienti`**, non con l'id utente. Il nuovo metodo `CollegamentoRepository.mioPazienteId()` legge `pazienti` con `utente_id = utente autenticato` **e `stato = 'attivo'`**: chi si è scollegato e poi ricollegato ha più righe, e quelle archiviate non devono contare. Senza riga attiva restituisce `null` e la sezione mostra lo stato vuoto (di solito il router porta prima alla schermata del codice di invito). Nel finto l'id è `p1` (Marco), diverso apposta dall'id utente `finto-paziente`: un test fallisce se qualcuno usa l'id sbagliato.

### D34 · Versione corrente sempre, aggiornamento e rete assente

- La pagina legge `PianiRepository.corrente` e `ObiettiviRepository.corrente` all'apertura e si **ricarica da sola** quando i repository avvisano di un salvataggio. Sullo stesso telefono succede subito; tra due telefoni diversi l'app oggi **non ha un canale in tempo reale** (Supabase Realtime non è usato), quindi vale il **"tira per aggiornare"** (la scheda lo accetta) oppure riaprire la sezione.
- **UC_GP_4, flusso 2.2:** se l'aggiornamento fallisce e un piano è già a schermo, **resta quello** con l'avviso "Aggiornamento non riuscito: vedi l'ultimo piano scaricato". L'errore a tutta pagina con "Riprova" compare solo se non è mai stato caricato nulla. **Limite:** "l'ultimo piano scaricato" vale finché l'app resta aperta. Una copia sul telefono che sopravviva alla chiusura dell'app (cache offline) **non è stata fatta**: richiederebbe un pacchetto o un file locale con dati sanitari, una scelta da prendere insieme (RNF di sicurezza). Da decidere se serve per la demo.
- Se la nuova versione non ha più il giorno selezionato, la pagina passa al giorno di oggi o al primo del piano. Prima `PianoSolaLettura` avrebbe mostrato "Questo piano non ha giorni".

### D35 · Riuso di `PianoSolaLettura` e niente calcoli nuovi

La sezione usa `PianoSolaLettura` e `RigaVoce` con parametri **facoltativi**, i cui valori predefiniti lasciano lo storico delle versioni e l'editor come prima:

- `giornoIniziale` / `giornoOggi`: si apre sul giorno di oggi; la sua pillola dice **"Lun · oggi"** e il riepilogo **"Lunedì (oggi)"**. L'evidenza è anche **a testo**, non solo a colore (RNF_U_3).
- `intestazione`: la card "I tuoi obiettivi giornalieri" (kcal, proteine, carboidrati, grassi, come nel mock-up UI_GP_1) e "Piano aggiornato il gg/mm/aaaa" (`creato_il` della versione). L'intestazione della pagina dice "Piano versione N · dal gg/mm/aaaa".
- `macroPerPasto`: sotto ogni pasto proteine, carboidrati e grassi (da `macroPasto`).
- `alternativeEspandibili`: le alternative sono dietro **"Alternative (N)"** (pulsante alto 48 dp, stato aperto/chiuso annunciato al lettore di schermo). Aperte, mostrano "Al posto di X puoi scegliere:" e per ognuna alimento, grammi e kcal (da `macroVoce`). Le alternative non entrano nei totali (D24).
- Il totale del giorno e lo scostamento dagli obiettivi sono quelli di `RiepilogoGiorno` (`macroGiorno`, `scostamento`): **nessun totale ricalcolato con codice nuovo**.
- Il selettore mostra i **giorni del piano** (nel seed sono sempre tutti e sette). Se un piano non prevede un giorno, quella pillola non c'è: non si inventa un giorno vuoto.

Nessuna azione di modifica: niente pulsanti di aggiunta, cestini, maniglie o menu. L'unico pulsante a icona è il profilo nell'intestazione, come nelle altre sezioni.

### D36 · Sicurezza: cosa garantisce che il paziente non legga piani altrui

Nessuna migrazione nuova. In `002_rls.sql` la lettura di `piani`, `giorni`, `pasti`, `voci_pasto` e `alternative` passa da `privato.piano_leggibile`: il paziente legge solo le versioni **non in bozza** dei piani legati a una sua riga di `pazienti`. `obiettivi_select` usa `e_mio_collegamento`. Il paziente **non ha policy di scrittura** su queste tabelle: le policy `*_scrittura` di giorni, pasti, voci e alternative richiedono `piano_in_bozza_del_nut`, quelle di `piani` `nut_gestisce_piano` o `nut_segue`, quella di `obiettivi` `nut_segue` (verificato leggendo la 002). Il salvataggio passa da `salva_piano`, che controlla che il chiamante sia il nutrizionista. Il test esistente `supabase/tests/rls.sql` contiene "PAZ A1 · Legge solo il proprio piano". **Stanotte non è stato eseguito**: sul Mac non c'è PostgreSQL e Supabase non andava toccato. Va rieseguito domattina (`docs/prova-dieta.md`, punto 0).

### Come provarla senza Supabase

- `flutter run --dart-define=CENATO_RUOLO_FINTO=paziente`: Marco con **piano di prova** (7 giorni, alternative a colazione, pranzo e cena) e obiettivi 2000/110/230/65.
- `flutter run --dart-define=CENATO_RUOLO_FINTO=paziente --dart-define=CENATO_DIETA_FINTA=senza_piano`: **solo obiettivi**, stato vuoto.

I dati sono in `lib/data/finto/dieta_finta.dart` e li carica solo `main.dart`, non `DipendenzeFinte`: i test partono sempre senza piani.

### Per le altre schede

- **Oggi / check-in (MC):** `CollegamentoRepository.mioPazienteId()` dà l'id per `check_in.paziente_id` e per `PianiRepository.corrente`. Il piano di prova di `DietaFinta` può servire anche alla sezione Oggi in modalità finta.
- **Notifiche:** il "nuovo piano" visto dal paziente su un altro telefono oggi richiede il "tira per aggiornare" (D34). Una notifica o Realtime lo renderebbero automatico.

## Importazione del piano da file CSV (UC_GP_5, RF_GP_10, RF_GP_11, RNF_IN_4, RNF_P_4)

Scheda Trello: *[MC] Importazione del piano da file CSV*. Nessuna migrazione. Formato in `docs/formato-csv.md`, checklist in `docs/prova-importazione.md`.

### D37 · La conferma crea una bozza nell'editor, non assegna il piano

Il RAD (UC_GP_5, passo 7, e SC_GP_3, passo 8) dice che il sistema **crea il piano come bozza** e passa a UC_GP_1; la scheda Trello dice di creare la nuova versione "usando il repository dell'editor", che oggi la assegna subito al paziente. **Scelto da Mario Celzo il 28/11/2026: bozza nell'editor**, come il RAD. `ImportaPianoPage` restituisce il piano all'editor senza salvarlo; la versione nasce con "Salva e assegna". **Limite:** la bozza sta solo in memoria: uscendo senza salvare si perde (l'editor chiede conferma). Con modifiche non salvate, importare chiede prima di sostituirle.

### D38 · Abbinamento automatico solo con nomi identici

Un nome simile ("Riso" e "Riso basmati") non si abbina da solo: cambierebbe kcal e macro senza che il nutrizionista se ne accorga. Il confronto ignora maiuscole, accenti, spazi doppi e tipo di apostrofo (`normalizzaNome`). Per ogni nome si guarda **prima la cache** (`AlimentiRepository.cercaInCache`, nuovo) con le ricerche in cache **a gruppi di 8 in parallelo** (una alla volta sull'emulatore l'abbinamento del modello durava oltre 10 s, contro i 5 di RNF_P_4); solo per i nomi mancanti si usa la ricerca completa, una alla volta, per rispettare il limite di Open Food Facts (D11): con molti nomi nuovi alcuni possono restare da scegliere a mano. Con più alimenti dallo stesso nome si prende il primo (preferiti e recenti per primi) e l'anteprima mostra quale, con marca e kcal: si può cambiare.

### D39 · Note, orari e limiti

- La colonna `note` proposta dalla scheda si accetta e si mostra in anteprima, ma **non si salva**: nel database e nel modello del piano non c'è un campo note, e aggiungerlo richiederebbe una migrazione. Da segnalare se serve.
- Il file non ha l'orario: si usa quello proposto per il tipo di pasto, modificabile nell'editor. La data di inizio è oggi, modificabile.
- Quantità: stesse regole dell'editor (`validaQuantita`, massimo 5000 g, D20). Massimo **1000 righe** e **1 MB** come guardie tecniche contro il file sbagliato.
- Alla conferma gli alimenti scelti si salvano in cache e tra i recenti (`scegli`): prima della conferma l'importazione automatica non scrive nulla. "Scegli" e "Crea" fatti a mano invece salvano subito l'alimento, come nel resto dell'app.

### D40 · Ingresso, file e modello

- SC_GP_3 parla di una sezione "Piani" che non esiste: il pulsante **Importa da file** è nella schermata del piano nuovo e nel menu dell'editor.
- Scelta e salvataggio dei file passano da `FileCsv` (`file_picker`, già presente). Nessun filtro per estensione: su Android molti gestori di file mostrerebbero i `.csv` disattivati.
- Il modello (`assets/modello_piano.csv`, UTF-8 con BOM e `;`) usa i nomi degli alimenti di prova, così con i dati demo si abbina da solo.

## Verifica delle schede FASE 2 sul piano (04/12/2026)

Schede Trello: *Editor del piano*, *Alternative, giorno tipo con copia, pasti salvati e modelli*, *Sezione Dieta del paziente* (UC_GP_1, UC_GP_2, UC_GP_4, RF_GP_6, RF_GP_7, RF_GP_8, RF_GP_9, RF_GP_13, RF_GP_15, RF_GP_16). Provate sull'emulatore Android con i repository finti.

### D41 · Un pasto salvato prende il posto del pasto vuoto dello stesso tipo

Dopo "Crea piano" ogni giorno ha già i pasti scelti, vuoti. Inserire una colazione salvata ("Da pasto salvato") aggiungeva una **seconda** colazione e lasciava quella vuota, che poi bloccava il salvataggio ("pasto senza alimenti") finché non la si eliminava a mano. Ora `PianoAlimentare.inserisciPasto` sostituisce il pasto **vuoto** dello stesso tipo; se quel pasto ha già alimenti non si tocca e se ne aggiunge un altro, come con "Aggiungi pasto" (due spuntini restano possibili, RF_GP_1).

## Check-in del pasto a quattro stati (FASE 3, 04/12/2026)

Scheda Trello: *[MC] Check-in del pasto a quattro stati (sezione Oggi)* (UC_GD_1, SC_GD_1–SC_GD_3, SD_1, RF_GD_1–RF_GD_4, RNF_U_1, RNF_A_1). Da confermare con Mario e Renato.

### D42 · "Saltato" chiede conferma, come nel RAD

La scheda dice "Seguito/Saltato = 1 tap", UC_GD_1 (passo 3.7) dice "tocca Saltato e conferma" con nota facoltativa (3.8). Si segue il **RAD**: Saltato apre un foglio con la nota facoltativa e "Conferma". Sono 2 tocchi, dentro i 3 di RNF_U_1. Seguito resta a 1 tocco, Alternativa a 2 (si sceglie tra le sole alternative del piano), Fuori piano a 2–3.

### D43 · Ieri e Oggi nella stessa sezione

Per correggere "entro il giorno successivo" (RF_GD_3) il paziente deve vedere i pasti di ieri: in cima alla sezione Oggi c'è la scelta **Ieri / Oggi**. La finestra è la costante `giorniCorrezioneCheckIn = 1` in `lib/domain/regole/check_in.dart` [DA CONFERMARE], uguale a `public.giorni_correzione_checkin()` delle policy (migrazione 002). Limite noto: i pasti di ieri si leggono dalla versione **corrente** del piano; se oggi il nutrizionista ha salvato una nuova versione, ieri mostra i pasti nuovi (i check-in già fatti restano legati ai pasti della versione vecchia).

### D44 · Registrato solo dopo la conferma del server

`CheckInRepository.registra` restituisce la riga salvata o lancia `ErroreOperazione`; la sezione mostra il pasto come segnato solo dopo la risposta. Se l'invio fallisce la scelta resta sul pasto ("Hai scelto «Seguito»") con **Riprova**; durante l'invio i pulsanti del pasto sono disattivati (niente doppio invio). Su Supabase niente upsert di PostgREST: la UPDATE è concessa solo su `stato, alternativa_id, etichetta, nota`, quindi si fa INSERT e, sul vincolo unico (23505), UPDATE di quelle quattro colonne; una UPDATE che la RLS blocca non restituisce righe e vale "correzione oltre il termine" (UC_GD_1, 3.11).

### D45 · Indice di aderenza in un punto solo (provvisorio)

`aderenzaGiorno` e `mediaAderenza` in `lib/domain/regole/aderenza.dart`: media dei punti dei pasti previsti, non segnato = 0, pasti extra mai inclusi. I punti stanno nell'enum `StatoCheckIn`. È l'interfaccia provvisoria (TODO per la scheda di Renato "Calcolo aderenza, semaforo e dashboard"): il semaforo non è implementato qui.

**Da segnalare a Renato:** le policy dei check-in usano `current_date` del server (UTC). Tra mezzanotte e l'una (ora italiana; le due con l'ora legale) un check-in di "oggi" ha una data successiva a `current_date` e viene rifiutato. Non si è toccata la migrazione 002.

## Pasto extra e fuori piano rapido (FASE 3, 04/12/2026)

Scheda Trello: *[MC] Pasto extra e fuori piano rapido* (UC_GD_2, RF_GD_6, RF_GD_7, SC_GD_3, RNF_U_1).

### D46 · Tipo di pasto nel pasto extra (migrazione 010)

La scheda vuole il pasto extra con tipo di pasto, etichetta rapida e nota; `pasti_extra` (001) non aveva il tipo. La migrazione `010_pasti_extra_tipo.sql` aggiunge la colonna **facoltativa** `tipo` (enum `tipo_pasto`); nessuna policy nuova. **Da applicare** sul Supabase del gruppo prima della prova con il database, poi `supabase/tests/pasti_extra.sql` (7 OK). **Finché non è applicata, con Supabase le sezioni Oggi, Storico e Andamento non si caricano** (l'app legge la colonna `tipo` di `pasti_extra` e PostgREST rifiuta una colonna che non esiste): va applicata insieme al merge di queste schede, o prima.

### D47 · Etichette, tocchi e salvataggio

- Etichette in `lib/core/costanti/etichette_pasto.dart` (Pizza, Ristorante, Dolce, Aperitivo, Altro), uguali per "Fuori piano" e pasto extra. Nota breve di 140 caratteri al massimo (il database ne accetta 280).
- Fuori piano: etichetta **o** nota; "Salva" si attiva con almeno una. Tocchi: Fuori piano, etichetta, Salva = 3.
- Pasto extra: il tipo è proposto secondo l'ora (`tipoPerOrario`), quindi bastano "Pasto extra", etichetta e "Salva" (3 tocchi). Il foglio salva da sé: se l'invio fallisce resta aperto con "Riprova" e i dati scelti.
- L'aderenza ignora i pasti extra per costruzione: `aderenzaGiorno` riceve solo check-in (test in `test/pasto_extra_test.dart`).
- "L'etichetta è visibile al nutrizionista nel dettaglio paziente": il dettaglio paziente non esiste ancora (scheda di Renato); il dato è salvato in `check_in.etichetta` e `pasti_extra` e le policy lo rendono già leggibile al nutrizionista.

## Storico dei check-in (FASE 3, 04/12/2026)

Scheda Trello: *[MC] Storico dei check-in (paziente)* (UC_GD_3, RF_GD_8, NP_1_PAZ).

### D48 · Pagine per finestra di 14 giorni, solo giorni con dati

- `CheckInRepository.storico(pazienteId, al:)` restituisce i giorni con check-in o pasti extra nei 14 giorni fino ad `al`, dal più recente, e se ci sono dati più vecchi. Su Supabase è una lettura sola di `check_in` con i join su `pasti`, `alternative` → `alimenti` e `commenti`, più `pasti_extra` e il conteggio dei pasti previsti dei giorni toccati (per l'aderenza).
- Si mostrano **solo i giorni con almeno un dato**: un giorno senza nessun check-in non compare (nello storico del paziente non serve; il nutrizionista vede "non usa l'app" dalla data dell'ultimo check-in nella dashboard di Renato). Una finestra vuota si salta da sola.
- L'aderenza del giorno è `aderenzaGiorno` (D45) sui pasti previsti della versione del piano a cui si riferiscono i check-in.
- Accesso: Andamento → "Storico dei check-in" (`/paziente/andamento/storico`). Sola lettura: nessun pulsante di stato; la correzione resta in Oggi.

## Peso, grafici e sezione Andamento (FASE 3, 04/12/2026)

Scheda Trello: *[MC] Peso, grafici e sezione Andamento* (UC_GM_1, UC_GM_2, SC_GM_1, SC_GM_2, RF_GM_1, RF_GM_2, RF_GM_4). RF_GM_3 (misure aggiuntive) è priorità B: non implementata.

### D49 · Calcoli dell'andamento

In `lib/domain/regole/andamento.dart`, tutti sopra `aderenza.dart` (D45), senza una seconda formula:
- **Peso**: 20–300 kg con un decimale [DA CONFERMARE] (il database accetta 20–400). Variazione = ultima misura meno prima misura.
- **Indice di un giorno**: dai check-in dello storico; un giorno del percorso senza nessun check-in vale 0 (pasti previsti dal piano corrente per quel giorno della settimana, nessun punto); prima dell'inizio del piano e senza check-in nessun indice.
- **Confronto tra settimane**: i 7 giorni **fino a ieri** (oggi è ancora in corso) contro i 7 precedenti, con `mediaAderenza`. Tendenza "stabile" entro 2 punti percentuali [DA CONFERMARE]. Sotto i 7 giorni con check-in la sezione mostra un messaggio invece del confronto (casi limite della scheda).
- **Grafico dell'aderenza**: barre con la media di blocchi di 7 giorni; grafico del peso a linea. Periodi 4 settimane / 3 mesi / tutto. Con meno di 2 pesi o meno di 7 giorni di check-in, un messaggio al posto del grafico.

### D50 · Peso: una misura al giorno, anche dal nutrizionista

- `MisureRepository` (finto e Supabase) per paziente e nutrizionista. La seconda misura dello stesso giorno chiede "Sostituire il peso?" e poi aggiorna la stessa riga. Su Supabase la UPDATE è permessa solo a chi ha inserito la misura (policy `misure_peso_update`): se il paziente prova a sostituire un peso inserito dal nutrizionista (o il contrario) l'app lo spiega (`peso_altrui`).
- Il nutrizionista apre l'andamento di un paziente da **Pazienti → (paziente) → Andamento e peso** (`/nutrizionista/pazienti/:id/andamento`): stessa schermata e stessi grafici (widget riusabili in `lib/presentation/comuni/grafici_andamento.dart`), senza la voce Storico. Il dettaglio paziente completo resta della scheda di Renato.
- La sezione legge i check-in dell'ultimo anno in una sola richiesta; il periodo dei grafici filtra soltanto.

## Calcolo aderenza, semaforo e dashboard (FASE 3, 04/12/2026)

Scheda Trello: *[RM] Calcolo aderenza, semaforo e dashboard del nutrizionista* (UC_GAD_1, SC_GAD_1, SD_3, RF_GAD_1, RF_GAD_2, RF_GI_6, RNF_P_2, RNF_S_3). Da confermare con Renato.

### D51 · Una sola formula, in `lib/domain/regole/aderenza.dart`

La scheda chiedeva `lib/domain/aderenza.dart`; la funzione provvisoria di D45 stava già in `lib/domain/regole/aderenza.dart`, dove sono tutte le regole di dominio. Si è **consolidata lì** (niente secondo file): `aderenzaGiorno`, `mediaAderenza`, `aderenzaMedia3Giorni`, `semaforo`, `semaforoPaziente`. Soglie e costanti in `lib/domain/regole/soglie.dart` [DA VALIDARE], unico punto da cambiare; l'interfaccia le legge (anche il testo di spiegazione) e non le copia.

- **Finestra**: ieri e i 2 giorni prima (`giorniSemaforo = 3`), oggi escluso perché in corso, come il controllo in fondo a `supabase/seed.sql` e il confronto tra settimane (D49).
- **Pasti previsti di un giorno**: quelli della versione del piano **in vigore quel giorno** (l'ultima non in bozza con `data_inizio` ≤ giorno). Un giorno prima dell'inizio del piano non ha indice.
- **Meno di 3 giorni di dati** (piano iniziato da poco): media dei giorni disponibili.
- **Nessun dato** (grigio): nessun piano, o paziente che non ha **mai** fatto un check-in nei primi `giorniAttesaPrimoCheckIn = 3` giorni del piano [DA CONFERMARE]. Dopo, i pasti non segnati valgono 0 come per tutti, quindi chi smette di usare l'app diventa rosso in 3 giorni.
- **Bordi**: i confronti con le soglie hanno una tolleranza di 1e-9: una media che vale esattamente 0,8 sulla carta può uscire 0,7999… in virgola mobile e sarebbe diventata gialla (trovato dai test).
- **Archiviati**: fuori dal semaforo (nessuna pillola, solo "Archiviato"), in fondo all'elenco.

### D52 · Dashboard in una chiamata, calcolo in Dart (migrazione 011)

`public.dashboard_pazienti(p_paziente, p_giorni)` (`011_dashboard_pazienti.sql`, `security invoker`: valgono le RLS di chi chiama) restituisce in **una** richiesta, per ogni paziente del nutrizionista: nome, stato, inizio del piano, ultimo check-in, prossima e ultima visita e, per i giorni della finestra, **i pasti previsti e i check-in grezzi** (pasto e stato). Il punteggio non è in SQL: la tabella dei punti resterebbe copiata in due posti. L'app calcola media e semaforo con le funzioni di D51. La tabella `stati_aderenza` (001) resta inutilizzata: servirebbe solo con un calcolo pianificato lato server.

Prova (Postgres 16 locale con tutte le migrazioni e il seed): `supabase/tests/dashboard.sql`, 7 righe OK, 30 pazienti con piano e 10 giorni di check-in in **circa 95 ms** di esecuzione. Con il seed la funzione dà Marco verde, Sara gialla (0,71), Paolo rosso (0,13) come il controllo del seed. **Da applicare** sul Supabase del gruppo prima della prova con il database.

Ordine: rossi, gialli, nessun dato, verdi (poi per nome). Nella demo con dati finti (`CENATO_RUOLO_FINTO=nutrizionista`) ci sono Marco verde, Sara gialla, Paolo rosso, Chiara senza dati e Luca archiviato (`lib/data/finto/dashboard_finta.dart`).

## Dettaglio paziente (FASE 3, 04/12/2026)

Scheda Trello: *[RM] Dettaglio paziente (nutrizionista)* (UC_GAD_2, SC_GAD_1, SD_3, RF_GAD_3, RF_GV_3, NP_2_NUT). Da confermare con Renato.

### D53 · Dalla dashboard si apre il dettaglio, le azioni stanno lì

- Il tocco su un paziente della dashboard apre `/nutrizionista/pazienti/:id` (prima apriva un foglio di azioni). Intestazione con stato, semaforo (spiegazione al tocco), ultimo check-in, prossima e ultima visita: è la stessa riga di `dashboard_pazienti` chiesta per **un** paziente, quindi stesso calcolo della dashboard.
- **Azioni rapide** (chip brevi che vanno a capo, così a 320 dp con testo al 200% nessuna esce dallo schermo): Commenta, Piano, Obiettivi, Peso (alla visita), Visita. **Archivia / Riattiva** sono nel menu in alto (⋮); dopo l'operazione si torna all'elenco. Nessuna voce di eliminazione.
- **Schede** Check-in, Andamento, Commenti, Piano, Visite: ognuna carica i propri dati solo quando si apre (una richiesta per sezione). Check-in e Andamento **riusano** lo Storico e la sezione Andamento di Mario (stessi widget e grafici, parametri `pazienteId` e `incorporata`), senza duplicarli.
- **Visite**: prossima e ultima visita dalla riga della dashboard; "Fissa visita" porta al Calendario (aggancio, l'agenda è della fase 4) ed è disattivato se c'è già una visita futura (una sola alla volta, regola 7).
- **Archiviato**: niente azioni rapide, niente "Registra peso", "Modifica piano" e "Fissa visita"; resta solo Riattiva (se non si è scollegato da solo il paziente). Lo storico si consulta.
- **Paziente appena collegato**: semaforo "Nessun dato", Check-in con il messaggio "imposta gli obiettivi e il piano", Piano con "Crea il piano".
- Un id che non è tra i pazienti del nutrizionista dà "Paziente non trovato": la funzione filtra sul nutrizionista e le RLS non restituiscono nulla.
- `CaricamentoView` ora scorre come gli altri stati: dentro una scheda bassa non va in overflow.

## Aderenza per pasto (FASE 3, 04/12/2026)

Scheda Trello: *[RM] Aderenza per pasto (quale pasto salta di più)* (UC_GM_3, SC_GM_3, RF_GM_5). Da confermare con Renato.

### D54 · Griglia tipo di pasto × giorno, solo check-in registrati

- Calcolo in `lib/domain/regole/aderenza_per_pasto.dart`: per ogni cella numero di check-in, conteggi per stato e media dei punti con la **stessa tabella** di tutta l'app (`StatoCheckIn.punti`). Si raggruppa per **tipo di pasto** (non per voce), così un cambio di versione del piano non spezza i dati. I pasti extra non entrano.
- **Pasti non segnati**: non contano nella cella (la scheda chiede "numero check-in e conteggi per stato"; lo storico non dice di che tipo era un pasto non segnato in un giorno senza check-in). [DA CONFERMARE] Se si vogliono contare come 0 serve leggere i pasti previsti per giorno.
- **Soglia**: `minimoCheckInPerCella = 5` in `soglie.dart` [DA CONFERMARE]. **Attenzione**: una casella (es. cena del venerdì) riceve al massimo un check-in a settimana, quindi con il periodo predefinito di **4 settimane nessuna casella arriva a 5** e si vede sempre "Dati insufficienti"; servono le 8 settimane. Per non lasciare la sezione vuota c'è anche la colonna **Tutti** (totale del tipo di pasto su tutti i giorni), che con 4 settimane supera la soglia. Da decidere con Renato: soglia 3, periodo predefinito di 8 settimane, o così. Con il seed attuale (10 giorni di check-in) la griglia del database mostra solo la colonna Tutti.
- **Punti deboli**: le 3 caselle con abbastanza dati e media sotto la soglia del verde, dalla peggiore ("Cena del venerdì: 50%").
- **Interfaccia**: scheda "Per pasto" del dettaglio paziente, periodo 2 / 4 / 8 settimane, percentuale scritta in ogni casella (il colore usa le soglie del semaforo ma non è l'unica informazione), "–" sotto soglia con la spiegazione; tocco su una casella = conteggi per stato e "Apri nel piano". L'editor si apre sul piano, non sul pasto: aprire direttamente il pasto richiede una modifica all'editor, rinviata.
- **Nessuna funzione SQL**: basta una lettura dei check-in del periodo (già con il tipo di pasto, `CheckInRepository.giorni`), al massimo 8 settimane.

## Commento a un check-in (FASE 3, 04/12/2026)

Scheda Trello: *[RM] Commento a un check-in (nutrizionista)* (UC_GC_1, SC_GC_1, SD_3, RF_GC_1, RF_GN_6). Da confermare con Renato.

### D55 · Commento dal dettaglio, regole anche nel database (migrazione 012)

- Dal dettaglio paziente (scheda Check-in) il tocco su un pasto apre un foglio con stato, etichetta, nota, alternativa e i commenti già scritti con la data; sotto, "Scrivi un commento" con frasi rapide (Ottimo lavoro!, Continua così., Proviamo a cambiare la cena?, Ne parliamo alla prossima visita.) che si aggiungono al testo. Dopo l'invio: avviso "Commento inviato", lo storico si ricarica e il commento compare sotto il check-in ("Tu, data: ...").
- **Commento sul check-in**, non sul giorno: la tabella `commenti` ha solo `check_in_id` (001) e il RAD (UC_GC_1) parla di check-in. Il commento "sul giorno" della scheda non è implementato. [DA CONFERMARE]
- **Regole** (`lib/domain/regole/commenti.dart` e migrazione `012_commenti.sql`): testo 1-500 caratteri (il vincolo del database passa da 1000 a 500); modifica di un **proprio** commento entro 15 minuti [DA CONFERMARE] (la policy di update non trova più la riga dopo); si commenta solo un paziente **attivo** del nutrizionista (archiviato in sola lettura, D53); il paziente non ha nessuna policy di insert: non può rispondere, non è una chat.
- **Notifica** (RF_GN_6): un trigger `security definer` su `commenti` crea la riga in `notifiche` per l'utente del paziente, tipo `commento`, titolo generico "Nuovo commento dal tuo nutrizionista" e riferimento al check-in: **il testo del commento non va nella notifica**. La consegna push resta della scheda Notifiche.
- **Elenco per paziente**: è `CheckInRepository.ultimiCommenti` (già esistente) e i commenti di ogni check-in arrivano con lo storico; `CommentiRepository` ha solo `crea` e `modifica`.
- **Rete assente**: il foglio resta aperto con il testo e il pulsante diventa "Riprova". Nei log va solo il codice dell'errore, mai il testo.
- Prova SQL locale: `supabase/tests/commenti.sql`, 14 righe OK (anche: un altro nutrizionista e il paziente non possono scrivere, 501 caratteri rifiutati, modifica dopo 15 minuti senza effetto, paziente archiviato). Con 011 e 012 applicate anche tutti gli altri test SQL del repository restano verdi.

## Lettura dei commenti (FASE 3, 04/12/2026)

Scheda Trello: *[MC] Lettura dei commenti (paziente)* (UC_GC_2, RF_GC_2, RF_GM_4, RF_GD_8, NP_1_PAZ).

### D56 · Letti all'apertura della schermata Commenti, solo `letto_il` (migrazione 013)

- **Quando diventa letto**: all'apertura della schermata Commenti (voce "Commenti" in Andamento). Nella card "Ultimi commenti" e nello Storico i nuovi sono solo evidenziati ("Nuovo"), così il badge sulla voce Andamento resta finché il paziente non apre l'elenco. In quell'apertura restano evidenziati, alla successiva no. [DA CONFERMARE]
- **Permesso**: niente UPDATE sulla tabella per il paziente (una policy permetterebbe di toccare anche il testo). La RPC `segna_commenti_letti(p_paziente_id)` (`security definer`) cambia solo `letto_il`, solo dei commenti ai check-in di chi chiama; un altro paziente o il nutrizionista ricevono 42501.
- **Un solo widget** (`CommentoView`) in Andamento, Storico e Commenti; nel dettaglio paziente del nutrizionista niente "Nuovo" (è lo stato di lettura del paziente).
- **Badge**: conteggio dei non letti all'avvio, al cambio di sezione, al ritorno in primo piano e dopo "segna letti". Niente Realtime (vedi docs/notifiche.md).
- Seed: un commento non letto in più per Marco, per mostrare badge ed evidenza in demo.
- Prova SQL locale: `supabase/tests/commenti_letti.sql`, 9 righe OK.

## Promemoria e notifiche (FASE 3, 04/12/2026)

Scheda Trello: *[MC] Promemoria e notifiche (paziente e nutrizionista)* (UC_GN_1, UC_GN_2, SC_GN_1, RF_GN_1-RF_GN_4, RF_GN_6, RNF_IN_2). Dettagli in `docs/notifiche.md`.

### D57 · Notifiche locali + tabella `notifiche`, niente push remote (migrazione 014)

- **Locale/remoto**: promemoria (pasti, visita) locali con `flutter_local_notifications`; gli avvisi del server sono righe di `notifiche` lette all'apertura (campanella) e mostrate una volta come notifica locale. FCM non c'è: commento e nuovo piano suonano solo quando il paziente apre l'app. [DA CONFERMARE con il gruppo]
- **Orari per tipo di pasto** costanti (8, 11, 13, 17, 20), non l'orario scritto nel piano. Notifiche singole per 7 giorni, riprogrammate a ogni apertura e cambio (piano, check-in, preferenze); il pasto già segnato oggi non suona.
- **Preferenze** (UC_GN_2) in `preferenze_notifiche`: generale, per tipo di pasto (nuova colonna `pasti_attivi`), visite. Schermata Profilo > Promemoria.
- **Inattività** (RF_GN_3): soglia 3 giorni [DA CONFERMARE] in `giorniSenzaCheckInAvviso` e `giorni_senza_checkin_avviso()`; `genera_avvisi_inattivita()` all'apertura dell'app del nutrizionista, un avviso per paziente e per periodo di inattività, solo pazienti attivi, senza nome nel titolo.
- **Nuovo piano**: trigger su `piani` quando una versione diventa `corrente` (al posto dell'aggancio segnato in 008).
- **Permessi**: l'utente può cambiare solo `letta_il` ed `esito` delle proprie notifiche.
- **Visite**: promemoria 24 ore prima della prossima visita futura (se il momento è passato, niente); le righe "visita fissata/spostata/annullata" le crea la scheda "Avvisi sulle visite" (fase 4), la campanella le sa già mostrare.
- Prova SQL locale: `supabase/tests/notifiche.sql`, 19 righe OK.

### D58 · Design system chiaro e scuro (revisione grafica, PR "migliorie estetiche")

- **Tema scuro**: l'app segue l'impostazione del telefono (`ThemeMode.system`). Palette scura in `CenatoColori.scuro`, con gli stessi ruoli della chiara; i contrasti AA (testo 4,5:1, bordi e semaforo 3:1) sono verificati in `test/tema_test.dart` per entrambe.
- **Token** in `lib/core/tema/tema.dart`: `Spazi`, `Raggi`, `Durate`, ombre morbide e sfumatura delle intestazioni. Le pagine continuano a non scrivere colori a mano.
- **Componenti** in `lib/presentation/comuni/design.dart` (`SchedaEroe`, `AnelloProgresso`, `IllustrazioneVuota`, `BarraMacro`, `AvatarIniziali`, `GruppoVoci`, `Aptico`).
- **Semaforo**: i colori del RAD restano invariati nel tema chiaro; l'anello colorato attorno all'avatar ripete la pillola con testo e icona, non la sostituisce (RNF_U_3). Il riepilogo del triage conta i pazienti attivi per colore ed è un indicatore di attenzione, non una misura clinica.
- **Feedback aptico** leggero su check-in, peso salvato, cambio sezione e azioni rapide; le animazioni si annullano con "Riduci animazioni".
- Nessun requisito cambiato: testi, flussi e regole restano quelli del RAD.

## Agenda visite (FASE 4, 11/01/2027)

Schede Trello: *[RM] Disponibilità del nutrizionista e finestra di prenotazione*, *[RM] Calendario del nutrizionista*, *[MC] Prenotazione e annullamento della visita (paziente)*, *[MC] Avvisi sulle visite e collegamento con scheda cliente* (UC_GV_1-UC_GV_4, SC_GV_1-SC_GV_4, RF_GV_1-RF_GV_9, RF_GN_4, RF_GN_5, RNF_A_6). Prova guidata in `docs/prova-agenda.md`. RF_GV_10 (giorni non disponibili, priorità B) **non** si implementa.

### D59 · Slot calcolati in Dart, controllati dal database (migrazione 015)

- **Una sola funzione per gli slot**: `generaSlot` (`lib/domain/regole/slot.dart`), usata da calendario del nutrizionista, anteprima della Disponibilità e prenotazione del paziente. Gli slot partono dall'inizio di ogni fascia e si susseguono ogni `durata` minuti; l'ultimo, se incompleto, non esiste; a cambio ora legale un orario locale inesistente (02:30 dell'ultima domenica di marzo) non viene generato. Non c'è una RPC `slot_liberi`: gli slot non si salvano (come dice lo schema).
- **Il database ricontrolla sempre**: `privato.verifica_slot` (usata da `prenota_visita` e `sposta_visita`) rifà lo stesso calcolo; la doppia prenotazione resta impedita dal vincolo `visite_slot_unico` (23P01 → CN003 "Slot non più disponibile"). Il nutrizionista può fissare anche fuori dalla disponibilità (con avviso), non su un orario già occupato.
- **Fuso**: giorni e orari dell'agenda sono sempre **Europe/Rome** (`lib/domain/regole/fuso_agenda.dart`, `public.fuso_orario()`), qualunque sia il fuso del telefono; i test girano anche con `TZ=America/New_York`.
- **Il paziente non legge le visite degli altri**: per sapere quali slot sono occupati usa la RPC `intervalli_occupati(da, a)` (solo intervalli, max 120 giorni, nessun nome).
- **Stati (SCD_2)**: fissata/prenotata → annullata | svolta; annullata e svolta sono finali; una visita **Prenotata spostata dal nutrizionista diventa Fissata**. Il trigger `visite_transizione` rifiuta una visita attiva nel passato (CN005), le transizioni vietate (CN007) e "svolta" prima dell'inizio.
- **Segna svolta**: `segna_visite_svolte()` porta a Svolta le visite finite; si chiama quando il calendario o Visite si aprono e all'avvio dell'area paziente (niente cron sul piano gratuito). Il nutrizionista può anche segnare svolta una visita già iniziata.
- **Spostamento del paziente** [DA CONFERMARE]: RPC atomica `sposta_visita` (stesso stato, nuovo slot dentro **la sua finestra**, almeno 24 ore prima, CN003 se lo slot è preso). Estensione di SCD_2 (autotransizione); senza finestra aperta il paziente può solo annullare. Se si preferisce solo "annulla e prenota", basta togliere il pulsante "Sposta".
- **Costanti** (tutte [DA CONFERMARE], un solo punto): 24 ore di preavviso (`ore_minime_annullamento()` / `oreMinimeAnnullamento`), finestra predefinita che si apre 28 giorni dopo l'ultima visita e dura 14 giorni (`lib/domain/regole/visite.dart`), slot calcolati al massimo 60 giorni avanti, durate proposte 30/45/60/90 minuti (il database accetta 10-240).
- **Avvisi** (trigger `visite_notifica`): nutrizionista fissa/sposta/annulla → avviso al paziente; paziente prenota/annulla/sposta → avviso al nutrizionista; titoli generici con solo data e ora (`DD/MM alle HH:MM`), nessun nome né dato sanitario. L'avviso "puoi prenotare" lo crea `genera_avvisi_finestra()` quando il paziente apre l'app (uno per finestra, nessuno se ha già una visita futura). Al tocco il paziente va a Visite, il nutrizionista al Calendario.
- **Promemoria locale** della visita (24 ore prima, RF_GN_4): si riprogramma a ogni prenotazione/spostamento/annullamento (`dip.agenda` notifica la shell del paziente) e all'avvio; il testo usa l'ora di Roma.
- **Archiviazione/scollegamento**: le visite future si annullano già in `002_rls.sql` (`privato.annulla_visite_future`); provato in `supabase/tests/agenda.sql` e in `test/agenda_repository_test.dart`.
- **Archiviati e scollegati** non vedono la sezione di prenotazione (nessuna finestra attiva).
- Prova SQL locale: `supabase/tests/agenda.sql`, 73 righe OK.
