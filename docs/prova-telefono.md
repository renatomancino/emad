# Prova su telefono reale

Scheda Trello: *[MC] Build Android e prove su telefono reale* (fase 6). Si fa con l'APK di release (`docs/build-android.md`) e con i dati demo appena ricaricati (`supabase/seed.sql`). Queste prove **non** si possono fare in un ambiente senza telefono: le compila chi le esegue.

Telefono usato: ______________________ (modello, versione di Android) · Data: __________ · Chi: __________

## 1. Installazione e avvio

| Prova | Atteso | Esito |
|---|---|---|
| Installazione dell'APK | si installa; icona e nome **Cenato** | ☐ |
| Primo avvio | schermata di accesso, nessun errore su `.env` | ☐ |
| Avvio a freddo (RNF_P_1), 3 misure | < 3 s | ___ / ___ / ___ s ☐ |
| Accesso con `giulia@example.com` | dashboard con semaforo | ☐ |
| Chiudi e riapri l'app | resta dentro, senza nuovo login (RF_GA_2) | ☐ |

## 2. Nutrizionista (Giulia, poi Elena)

| Prova | Atteso | Esito |
|---|---|---|
| Dashboard (RNF_P_2), Wi-Fi e 4G | < 2 s; Marco verde, Sara gialla, Paolo rosso | Wi-Fi ___ s, 4G ___ s ☐ |
| Campanella | avviso di inattività per Paolo | ☐ |
| Dettaglio di Sara → commento su un check-in | salvato; Sara lo vede | ☐ |
| Editor del piano → ricerca "yogurt" (RNF_P_3) | risultati < 2 s, attribuzione Open Food Facts visibile | ___ s ☐ |
| Scansione barcode (RNF_IN_3) | chiede il permesso della fotocamera; legge un EAN | ☐ |
| Permesso fotocamera negato | messaggio chiaro, resta la ricerca per nome | ☐ |
| Importa CSV (RNF_P_4) | anteprima < 5 s; errori elencati senza creare dati | ___ s ☐ |
| Calendario | visite di Sara e Paolo, slot liberi | ☐ |
| Elena → Invita | errore del limite Free con le due vie d'uscita | ☐ |

## 3. Paziente (Marco)

| Prova | Atteso | Esito |
|---|---|---|
| Oggi → pranzo → Seguito | 1 tocco, riepilogo aggiornato | ☐ |
| Fuori piano con etichetta | 3 tocchi | ☐ |
| Modalità aereo → check-in | messaggio d'errore con "Riprova", la scelta non si perde (RNF_A_1) | ☐ |
| Andamento | grafico del peso, commento "Nuovo" | ☐ |
| Visite → Prenota | slot nella finestra, conferma immediata | ☐ |
| Seconda prenotazione | rifiutata con messaggio | ☐ |
| Promemoria → attiva i pasti | Android chiede il permesso delle notifiche (13+) | ☐ |
| Promemoria a schermo spento (RF_GN_1) | arriva all'orario (attendere o impostare l'orario vicino) | ☐ |
| Riavvio del telefono | i promemoria restano programmati | ☐ |

## 4. Accessibilità (RNF_U_3)

| Prova | Atteso | Esito |
|---|---|---|
| Impostazioni → Dimensioni carattere al massimo | nessun testo tagliato o sovrapposto in Oggi, Dieta, Pazienti, Visite | ☐ |
| TalkBack sulla dashboard | legge nome, stato e colore del semaforo | ☐ |
| Tema scuro di sistema | testi leggibili | ☐ |

## Problemi trovati

| # | Schermata | Cosa succede | Gravità | Corretto in |
|---|---|---|---|---|
| | | | | |

I tempi misurati vanno riportati anche nella checklist di `docs/verifica-rnf.md`.
