# Prova del check-in dei pasti (sezione Oggi)

Requisiti: `UC_GD_1`, `SC_GD_1`–`SC_GD_3`, `SD_1`, `RF_GD_1`–`RF_GD_4`, `RNF_U_1`, `RNF_A_1`. Decisioni D42–D45 in `docs/decisioni-sviluppo.md`. Tempo: circa 10 minuti.

## Senza Supabase (dati fittizi)

```bash
flutter run --dart-define=CENATO_RUOLO_FINTO=paziente --dart-define=CENATO_RETE_FINTA=instabile
```

Con `CENATO_RETE_FINTA=instabile` il **primo** invio di ogni pasto fallisce come se mancasse la rete; il secondo riesce. Senza l'opzione tutti gli invii riescono.

| # | Cosa fai | Atteso |
|---|---|---|
| 1 | Apri l'app (sezione Oggi) | Data di oggi, scelta Ieri/Oggi, riepilogo "0 di 4 pasti segnati", obiettivo 2000 kcal, quattro pasti con i pulsanti Seguito, Alternativa, Fuori piano, Saltato |
| 2 | Colazione → **Seguito** | Avviso rosso "Check-in non salvato… Hai scelto «Seguito»" con **Riprova**; il riepilogo resta a 0 |
| 3 | Tocca **Riprova** | "Colazione: seguito, salvato."; riepilogo 1 di 4, pillola verde |
| 4 | Colazione → **Alternativa** | Foglio con le sole alternative del piano (Fette biscottate 35 g), nessun campo di testo; un tocco la sceglie e corregge il check-in |
| 5 | Spuntino | "Alternativa" disattivato: il piano non ne prevede |
| 6 | Pranzo → **Fuori piano** | Foglio con nota breve; "Salva" si attiva solo con una nota (prima volta: errore e Riprova) |
| 7 | Cena → **Saltato** | Foglio di conferma con nota facoltativa; "Conferma" salva |
| 8 | Tocca **Ieri** | Data di ieri, 2 di 4 pasti già segnati; si possono segnare gli altri due |

Provato sull'emulatore Android il 04/12/2026: passi 1–5 e 8.

## Con Supabase

Il check-in di un paziente reale va provato con un piano assegnato. Attenzione: tra mezzanotte e l'una il database può rifiutare il check-in di oggi (D45).

## Pasto extra e fuori piano rapido

| # | Cosa fai | Atteso |
|---|---|---|
| 9 | In fondo alla sezione: **Pasto extra** | Foglio con tipo già scelto secondo l'ora, etichette rapide, nota facoltativa (0/140) |
| 10 | Tocca **Aperitivo** → **Salva** | (con rete instabile) "Pasto extra non salvato…" con Riprova, il foglio resta aperto con l'etichetta scelta |
| 11 | **Riprova** | "Pasto extra salvato."; in fondo "Pasti extra: Pranzo · Aperitivo — Non contano nell'aderenza"; il riepilogo dei pasti non cambia |
| 12 | Un pasto → **Fuori piano** → **Pizza** → **Salva** | Il pasto mostra "Fuori piano" e sotto "Pizza" |

Provato sull'emulatore Android il 04/12/2026: passi 9–12.

## Storico dei check-in

```bash
flutter run --dart-define=CENATO_RUOLO_FINTO=paziente
```

| # | Cosa fai | Atteso |
|---|---|---|
| 13 | Andamento → **Storico dei check-in** | Giorni dal più recente (ieri per primo, 2 di 4 pasti), aderenza del giorno, pillole di stato con i colori di Oggi |
| 14 | Guarda un giorno con un fuori piano | Etichetta "Pizza", commento "Il tuo nutrizionista: …" in evidenza, "Pasto extra: Merenda · Dolce" con la nota che non conta |
| 15 | Scorri fino in fondo | Le pagine si caricano da sole; in fondo "Inizio dello storico" (35 giorni di dati) |
| 16 | Tira verso il basso in cima | Si ricarica dall'inizio |

Provato sull'emulatore Android il 04/12/2026: passi 13–15.

## Rete simulata (solo dati finti)

`--dart-define=CENATO_RETE_FINTA=…`:

| Valore | Effetto | Che cosa si prova |
|---|---|---|
| `instabile` | Il primo invio di ogni check-in, pasto extra e peso fallisce | Avviso e "Riprova" senza perdere la scelta |
| `lenta` | Ogni check-in aspetta 3 secondi | Pulsanti disattivati e barra durante il salvataggio, un secondo tocco non invia nulla |
| `assente` | Check-in, storico e pesi non rispondono per 60 secondi dall'avvio | Pagina di errore con "Riprova" in Oggi e Andamento; dopo 60 s "Riprova" carica |
| `interrotta` | Tutto funziona per 20 s, poi manca la rete per 60 s | Storico: "tira per aggiornare" senza rete lascia i giorni già visti; riaperto senza rete mostra l'errore e "Riprova" |

## Prove a schermo del 04/12/2026 (emulatore Android)

Provati a schermo: Seguito, Alternativa (solo quelle del piano), Fuori piano con etichetta e con sola nota, Saltato con conferma, Ieri/Oggi, avviso e Riprova con rete instabile, pagina di errore con rete assente e ripresa, pulsanti disattivati durante un salvataggio lento con due tocchi ravvicinati, pasto extra con errore e Riprova, Storico con 35 giorni fino in fondo, stato vuoto, errore e aggiornamento fallito.

Non provati a schermo (solo test automatici): il **numero** di salvataggi dopo il doppio tocco (a schermo si vede solo che il secondo tocco non fa nulla), la correzione rifiutata oltre il termine (con Ieri/Oggi non si raggiunge l'altro ieri), carattere di sistema al massimo e TalkBack.
