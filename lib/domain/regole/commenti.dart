/// Regole del commento a un check-in (UC_GC_1, SC_GC_1, RF_GC_1). Il
/// database applica gli stessi limiti (migrazione 012).
library;

/// Lunghezza massima del testo (scheda: 500 caratteri).
const int lunghezzaMassimaCommento = 500;

/// [DA CONFERMARE] Minuti entro cui il nutrizionista può modificare un
/// proprio commento (scheda: 15).
const int minutiModificaCommento = 15;

/// Frasi rapide da inserire nel campo (facoltative, modificabili).
const frasiRapideCommento = [
  'Ottimo lavoro!',
  'Continua così.',
  'Proviamo a cambiare la cena?',
  'Ne parliamo alla prossima visita.',
];

/// Messaggio di errore per il testo, `null` se va bene.
String? validaCommento(String testo) {
  final t = testo.trim();
  if (t.isEmpty) return 'Scrivi un commento.';
  if (t.length > lunghezzaMassimaCommento) {
    return 'Al massimo $lunghezzaMassimaCommento caratteri '
        '(ora ${t.length}).';
  }
  return null;
}

/// `true` se un commento scritto a [creatoIl] si può ancora modificare.
bool commentoModificabile(DateTime creatoIl, DateTime adesso) =>
    adesso.difference(creatoIl) <
    const Duration(minutes: minutiModificaCommento);
