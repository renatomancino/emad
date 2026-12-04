# Prova della sezione Andamento (peso e grafici)

Requisiti: `UC_GM_1`, `UC_GM_2`, `SC_GM_1`, `SC_GM_2`, `RF_GM_1`, `RF_GM_2`, `RF_GM_4`. Decisioni D49–D50. Tempo: circa 10 minuti.

## Molti dati (35 giorni di check-in, un peso ogni 5 giorni)

```bash
flutter run --dart-define=CENATO_RUOLO_FINTO=paziente
```

| # | Cosa fai | Atteso |
|---|---|---|
| 1 | Apri **Andamento** | Peso attuale (72,2 kg) e "-1,8 kg dall'inizio"; aderenza dell'ultima settimana con freccia e confronto con la precedente |
| 2 | Guarda i grafici | Linea del peso in discesa; barre dell'aderenza per settimana (0–100%) |
| 3 | **Registra peso** → 71,9 → Salva | "Peso salvato: 71,9 kg."; il punto compare a destra nel grafico e la variazione si aggiorna |
| 4 | Di nuovo **Registra peso** lo stesso giorno | Chiede "Sostituire il peso?"; con "Sostituisci" resta una sola misura |
| 5 | Scrivi 500 | "Il peso deve essere tra 20 e 300 kg." |
| 6 | Tocca **3 mesi** e **Tutto** | I grafici cambiano periodo |
| 7 | Ultimi commenti e **Storico dei check-in** | Tre commenti del nutrizionista; la voce apre lo storico |

## Pochi dati

```bash
flutter run --dart-define=CENATO_RUOLO_FINTO=paziente --dart-define=CENATO_DATI_FINTI=pochi
```

Un solo peso ("Prima misura") e 3 giorni di check-in: al posto dei grafici "Registra almeno due pesi…" e "Servono almeno 7 giorni di check-in…"; niente confronto tra settimane.

## Nutrizionista

```bash
flutter run --dart-define=CENATO_RUOLO_FINTO=nutrizionista
```

Pazienti → Marco → **Andamento e peso** → **Registra peso** → 80 → Salva: "Andamento di Marco", peso 80 kg.

Provato sull'emulatore Android il 04/12/2026: passi 1–3, "pochi dati" e nutrizionista. Con rete instabile (`CENATO_RETE_FINTA=instabile`) il primo salvataggio del peso fallisce con "Riprova".

Prove a schermo aggiunte il 04/12/2026: peso 500 rifiutato ("tra 20 e 300 kg"), seconda misura dello stesso giorno con "Sostituire il peso?" e sostituzione, errore con rete assente e "Riprova". Non provato a schermo: il rifiuto di sostituire un peso inserito da un'altra persona (serve un secondo utente; coperto dai test).
