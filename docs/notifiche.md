# Notifiche di Cenato: cosa è locale e cosa servirebbe push

Scheda Trello: *[MC] Promemoria e notifiche (paziente e nutrizionista)*.
Requisiti: UC_GN_1, UC_GN_2, SC_GN_1, RF_GN_1, RF_GN_2, RF_GN_3, RF_GN_4,
RF_GN_6, RNF_IN_2 (servizio di notifica "da confermare").

## Scelta per l'MVP

**Niente notifiche push remote** (Firebase Cloud Messaging o APNs). Per la
demo bastano:

1. **notifiche locali programmate** sul telefono (`flutter_local_notifications`)
   per tutto ciò che si conosce in anticipo: promemoria dei pasti e della
   visita;
2. **righe della tabella `notifiche`** create dal database per gli eventi che
   nascono sul server (commento, nuovo piano, visite, inattività). L'app le
   legge **all'apertura e al ritorno in primo piano**: le mostra nella
   campanella e, una volta sola, anche come notifica locale (colonna `esito`:
   `programmata` → `inviata`).

È una scelta consapevole: FCM richiede un progetto Firebase, il file
`google-services.json`, una Edge Function con la chiave del server e la
gestione dei token dei dispositivi. Per un MVP mostrato in live demo il
costo non vale il beneficio, e il RAD lascia aperto il servizio (RNF_IN_2).

## Tabella riassuntiva

| Notifica | Requisito | Come arriva nell'MVP | Con push remote (FCM) |
|---|---|---|---|
| Promemoria check-in ai pasti | RF_GN_1, RF_GN_2, SC_GN_1 | **Locale**, programmata per i prossimi 7 giorni, agli orari per tipo di pasto | Uguale (resta locale) |
| Promemoria della visita | RF_GN_4 | **Locale**, 24 ore prima della prossima visita | Uguale (resta locale) |
| Commento del nutrizionista | RF_GN_6 | Riga in `notifiche` (trigger, 012) → campanella + notifica locale **all'apertura dell'app** | Push immediato anche ad app chiusa |
| Nuovo piano | RF_GN_6 | Riga in `notifiche` (trigger, 014) → come sopra | Push immediato |
| Visita fissata / spostata / annullata | UC_GV_1 | La campanella le mostra; le righe le creerà la scheda "Avvisi sulle visite" (fase 4) | Push immediato |
| Paziente senza check-in da 3+ giorni (al nutrizionista) | RF_GN_3 | `genera_avvisi_inattivita()` all'apertura dell'app del nutrizionista → riga + notifica locale | Job pianificato (pg_cron o Edge Function) + push |

**Limite da dire in demo**: commento e nuovo piano non suonano sul telefono
del paziente finché il paziente non apre l'app; dentro l'app li vede subito
nella campanella e nel badge.

## Dettagli

- **Orari** (costanti in `lib/domain/regole/notifiche.dart`): colazione 8:00,
  spuntino 11:00, pranzo 13:00, merenda 17:00, cena 20:00. Solo i pasti
  previsti dal piano in quel giorno, solo i tipi attivi nelle preferenze,
  niente pasti di oggi già segnati.
- **Notifiche singole, non ripetute**: si programmano 7 giorni alla volta e si
  riprogrammano all'apertura, al ritorno in primo piano, dopo un check-in,
  quando cambia il piano e quando cambiano le preferenze. Così un pasto già
  segnato non suona e un piano nuovo sostituisce subito i vecchi orari. Se il
  paziente non apre l'app per più di 7 giorni i promemoria si fermano.
- **Modalità inexact** (`AndroidScheduleMode.inexactAllowWhileIdle`): non
  serve il permesso degli allarmi esatti (Android 14 lo nega per default);
  in risparmio energetico Android può ritardare il promemoria di qualche
  minuto.
- **Permesso** `POST_NOTIFICATIONS` (Android 13+): chiesto all'apertura
  dell'area paziente se i promemoria sono attivi, e da Profilo > Promemoria.
  Se negato, Profilo > Promemoria spiega come attivarle (Impostazioni > App >
  Cenato > Notifiche) con un pulsante per le impostazioni; l'app resta
  usabile e le preferenze si salvano lo stesso.
- **Testi senza dati sanitari**: "È ora del check-in del pranzo.", "Nuovo
  commento dal tuo nutrizionista", "Un paziente non fa check-in da 3 giorni o
  più" (senza nome: la notifica può comparire sulla schermata di blocco).
  Nessun tracciamento, nessun servizio di terze parti.
- **Uscita dall'account**: tutte le notifiche locali vengono annullate.
- **Tocco su una notifica di sistema**: apre l'app sulla sezione iniziale (non
  ancora la schermata collegata). Dalla campanella invece il tocco apre
  Commenti, Dieta, Visite o il dettaglio paziente.

## Per passare a FCM in futuro

1. Progetto Firebase, `google-services.json` (non nel repository) e plugin
   `firebase_messaging`.
2. Tabella `dispositivi (utente_id, token, piattaforma)` con RLS.
3. Edge Function `invia_notifica` chiamata da un trigger (o da un webhook del
   database) su `insert into notifiche`, con la chiave del server tra i
   segreti di Supabase.
4. pg_cron per `genera_avvisi_inattivita()` una volta al giorno.

I promemoria dei pasti e della visita restano comunque locali.

## Provare con i dati finti (senza Supabase)

Con `CENATO_RUOLO_FINTO` le notifiche locali sono finte (non compare nulla
sul telefono). Per vedere quelle vere:

```
flutter run --dart-define=CENATO_RUOLO_FINTO=paziente --dart-define=CENATO_NOTIFICHE_VERE=si
flutter run --dart-define=CENATO_RUOLO_FINTO=nutrizionista --dart-define=CENATO_NOTIFICHE_VERE=si
```

- Paziente: richiesta del permesso all'avvio, promemoria dei pasti del piano
  di prova, notifica "Il tuo nutrizionista ha aggiornato il piano" (appena il
  permesso è concesso), notifica di prova da Profilo > Promemoria.
- Nutrizionista: Paolo (rosso) non fa check-in da 4 giorni, quindi all'avvio
  arriva l'avviso di inattività e la campanella di Pazienti segna 1 (come nel
  seed SQL).
- Gli avvisi del server si segnano "consegnati" solo se il permesso è
  concesso: se lo neghi e poi lo concedi, arrivano al ritorno nell'app.

## Prova sul telefono (thread locale)

1. Applicare `014_notifiche.sql` (dopo 010-013) ed eseguire
   `supabase/tests/notifiche.sql`.
2. Android 13+: al primo accesso come paziente compare la richiesta del
   permesso. Rifiutare: Profilo > Promemoria mostra la spiegazione, l'app
   funziona. Poi "Consenti notifiche" o le impostazioni.
3. Profilo > Promemoria > "Invia una notifica di prova": arriva subito.
4. Promemoria vero: con l'emulatore, impostare l'ora del telefono a pochi
   minuti prima di un orario del piano (es. 12:58), riaprire l'app e
   attendere le 13:00 (qualche minuto di tolleranza: modalità inexact).
5. Spegnere "Pranzo" in Profilo > Promemoria e ripetere: non arriva.
6. Come Giulia commentare un check-in di Marco; come Marco riaprire l'app:
   notifica "Nuovo commento dal tuo nutrizionista", campanella con 1.
7. Come Giulia: campanella su Pazienti con l'avviso per chi non fa check-in
   da 3+ giorni (nei dati di prova c'è un paziente "rosso").
