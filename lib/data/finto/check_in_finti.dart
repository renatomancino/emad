import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/misura_peso.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/modelli/piano_alimentare.dart' show TipoPasto;
import '../../domain/regole/check_in.dart';
import 'dieta_finta.dart';
import 'dipendenze_finte.dart';

/// Check-in fittizi del paziente simulato per provare l'app senza Supabase
/// (`CENATO_RUOLO_FINTO=paziente`). Date **relative a oggi**: 35 giorni
/// passati con stati vari, ieri solo colazione e spuntino (per provare la
/// correzione), oggi niente. Nessun dato reale.
///
/// Come `DietaFinta`, li carica solo `main.dart`: i test partono vuoti.
abstract final class CheckInFinti {
  /// Giorni passati con check-in.
  static const giorni = 35;

  /// Sequenza fissa di stati (niente casualità: la prova è ripetibile).
  /// Soprattutto pasti seguiti, qualche alternativa, fuori piano e saltato.
  static const _sequenza = [
    StatoCheckIn.seguito,
    StatoCheckIn.seguito,
    StatoCheckIn.alternativa,
    StatoCheckIn.seguito,
    StatoCheckIn.fuoriPiano,
    StatoCheckIn.seguito,
    StatoCheckIn.seguito,
    StatoCheckIn.saltato,
    StatoCheckIn.seguito,
    StatoCheckIn.seguito,
    StatoCheckIn.seguito,
  ];

  /// [quantiGiorni] < [giorni] dà la variante "pochi dati" per provare i
  /// messaggi della sezione Andamento (`CENATO_DATI_FINTI=pochi`): pochi
  /// giorni di check-in e un solo peso.
  static Future<void> carica(
    DipendenzeFinte finte, {
    DateTime? oggi,
    int quantiGiorni = giorni,
  }) async {
    final piano = await finte.piani.corrente(DietaFinta.pazienteId);
    if (piano == null) return;
    final giorno0 = soloData(oggi ?? DateTime.now());
    final righe = <CheckIn>[];
    var n = 0;
    for (var d = quantiGiorni; d >= 1; d--) {
      final data = giorno0.subtract(Duration(days: d));
      final pasti = piano.giorno(data.weekday)?.pasti ?? const [];
      for (var i = 0; i < pasti.length; i++) {
        final pasto = pasti[i];
        // Ieri: solo i primi due pasti, gli altri restano da segnare.
        if (d == 1 && i >= 2) continue;
        // Ogni tanto un pasto non segnato (vale 0).
        if (d > 1 && (d * 7 + i) % 13 == 0) continue;
        var stato = _sequenza[(n++) % _sequenza.length];
        final alternative = [
          for (final v in pasto.voci)
            for (final a in v.alternative)
              if (a.id != null) a.id!,
        ];
        // Un pasto senza alternative non può essere "Alternativa".
        if (stato == StatoCheckIn.alternativa && alternative.isEmpty) {
          stato = StatoCheckIn.seguito;
        }
        righe.add(
          CheckIn(
            pastoId: pasto.chiave,
            data: data,
            stato: stato,
            alternativaId: stato == StatoCheckIn.alternativa
                ? alternative.first
                : null,
            etichetta: stato == StatoCheckIn.fuoriPiano ? 'Pizza' : null,
            nota: stato == StatoCheckIn.saltato ? 'Riunione al lavoro' : null,
          ),
        );
      }
    }
    finte.checkIn.precarica(DietaFinta.pazienteId, righe);
    // Qualche commento del nutrizionista (RF_GD_8): sul fuori piano e sul
    // saltato più recenti e su un giorno andato bene.
    final salvate = finte.checkIn.righeDi(DietaFinta.pazienteId)
      ..sort((a, b) => b.data.compareTo(a.data));
    final commenti = {
      StatoCheckIn.fuoriPiano:
          'Nessun problema per la pizza: il giorno dopo torna al piano.',
      StatoCheckIn.saltato: 'Se salti il pranzo, uno spuntino con yogurt aiuta ad arrivare a cena.',
      StatoCheckIn.alternativa: 'Ottima scelta l\'alternativa, continua così!',
    };
    for (final e in commenti.entries) {
      final c = salvate.where((c) => c.stato == e.key).firstOrNull;
      if (c != null) {
        finte.checkIn.commenta(
          c.id!,
          e.value,
          il: c.data.add(const Duration(hours: 21)),
        );
      }
    }
    // Pesi (RF_GM_1): ogni 5 giorni, in lenta discesa; uno solo con pochi
    // dati.
    finte.misure.precarica(DietaFinta.pazienteId, [
      if (quantiGiorni < giorni)
        MisuraPeso(
          data: giorno0.subtract(const Duration(days: 2)),
          valoreKg: 74,
        )
      else
        for (var d = quantiGiorni; d >= 1; d -= 5)
          MisuraPeso(
            data: giorno0.subtract(Duration(days: d)),
            valoreKg: ((74.0 - (quantiGiorni - d) * 0.06) * 10).round() / 10,
          ),
    ]);
    if (quantiGiorni < giorni) return;
    // Qualche pasto extra (RF_GD_6), fuori dal punteggio.
    finte.checkIn.precaricaExtra(DietaFinta.pazienteId, [
      for (final d in const [2, 6, 13, 20, 27])
        PastoExtra(
          data: giorno0.subtract(Duration(days: d)),
          tipo: d.isEven ? TipoPasto.merenda : TipoPasto.spuntino,
          etichetta: d.isEven ? 'Dolce' : 'Aperitivo',
          nota: d == 6 ? 'Compleanno di un collega' : null,
        ),
    ]);
  }
}
