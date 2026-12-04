import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/misura_peso.dart';
import '../../domain/modelli/paziente.dart';
import '../../domain/regole/check_in.dart';
import 'dieta_finta.dart';
import 'dipendenze_finte.dart';

/// Dati fittizi del **nutrizionista** simulato
/// (`CENATO_RUOLO_FINTO=nutrizionista`): Marco verde (con la cena del venerdì
/// spesso fuori piano, per l'aderenza per pasto), Sara gialla, Paolo rosso
/// e fermo da 4 giorni (avviso di inattività, RF_GN_3),
/// Luca archiviato. 60 giorni di check-in, così la griglia dell'aderenza per
/// pasto ha abbastanza dati con il periodo di 8 settimane. Date relative a
/// oggi, nessun dato reale. Li carica solo `main.dart`: i test partono vuoti.
abstract final class DashboardFinta {
  static const giorni = 60;

  static Future<void> carica(DipendenzeFinte finte, {DateTime? oggi}) async {
    final giorno0 = soloData(oggi ?? DateTime.now());
    for (final id in const ['p1', 'p2', 'p3', 'p4']) {
      await finte.piani.salva(
        id,
        DietaFinta.piano().copyWith(
          dataInizio: giorno0.subtract(const Duration(days: giorni)),
        ),
      );
    }
    for (final id in const ['p1', 'p2', 'p3']) {
      final piano = await finte.piani.corrente(id);
      if (piano == null) continue;
      final righe = <CheckIn>[];
      for (var d = giorni; d >= 1; d--) {
        final data = giorno0.subtract(Duration(days: d));
        final pasti = piano.giorno(data.weekday)?.pasti ?? const [];
        for (var i = 0; i < pasti.length; i++) {
          final stato = _stato(id, d, i, data.weekday);
          if (stato == null) continue; // non registrato: vale 0
          righe.add(
            CheckIn(
              pastoId: pasti[i].chiave,
              data: data,
              stato: stato,
              etichetta: stato == StatoCheckIn.fuoriPiano
                  ? (id == 'p1' ? 'Pizza' : 'Ristorante')
                  : null,
              nota: stato == StatoCheckIn.saltato && d.isEven
                  ? 'Poco tempo'
                  : null,
            ),
          );
        }
      }
      finte.checkIn.precarica(id, righe);
    }
    final paolo = finte.checkIn.righeDi('p3')
      ..sort((a, b) => b.data.compareTo(a.data));
    final saltato = paolo
        .where((c) => c.stato == StatoCheckIn.saltato)
        .firstOrNull;
    if (saltato != null) {
      finte.checkIn.commenta(
        saltato.id!,
        'Vedo che il pranzo salta spesso: ne parliamo alla prossima visita?',
        il: saltato.data.add(const Duration(hours: 21)),
      );
    }
    finte.misure.precarica('p1', [
      for (var d = 56; d >= 0; d -= 7)
        MisuraPeso(
          data: giorno0.subtract(Duration(days: d)),
          valoreKg: ((84 - (56 - d) * 0.05) * 10).round() / 10,
        ),
    ]);
    finte.dati.ultimeVisite['p1'] = giorno0
        .subtract(const Duration(days: 30))
        .add(const Duration(hours: 10, minutes: 30));
    finte.dati.prossimeVisite['p2'] = giorno0.add(
      const Duration(days: 7, hours: 9, minutes: 45),
    );
    finte.dati.prossimeVisite['p3'] = giorno0.add(
      const Duration(days: 10, hours: 11, minutes: 15),
    );
    // Un paziente appena collegato, senza check-in: semaforo "nessun dato".
    finte.dati.pazienti.add(
      PazienteElenco(
        id: 'p5',
        nome: 'Chiara',
        stato: StatoPaziente.attivo,
        dataCollegamento: giorno0,
      ),
    );
  }

  /// Stato del pasto [i] (0 colazione … 3 cena) [d] giorni fa; `null` =
  /// non registrato.
  static StatoCheckIn? _stato(String id, int d, int i, int giornoSettimana) {
    switch (id) {
      case 'p1': // verde
        if (i == 3 && giornoSettimana == DateTime.friday) {
          return d % 3 == 0 ? StatoCheckIn.saltato : StatoCheckIn.fuoriPiano;
        }
        return StatoCheckIn.seguito;
      case 'p2': // giallo
        if (i == 1 && d.isOdd) return StatoCheckIn.saltato;
        if (i == 3) return StatoCheckIn.fuoriPiano;
        return StatoCheckIn.seguito;
      default: // rosso, e nessun check-in negli ultimi 3 giorni: avviso di
        // inattività al nutrizionista (RF_GN_3), come Paolo nel seed SQL.
        if (d < 4) return null;
        if (i == 2) return StatoCheckIn.saltato;
        if (i == 3 && d % 3 == 0) return StatoCheckIn.fuoriPiano;
        if (i == 0 && d.isEven) return StatoCheckIn.seguito;
        return null;
    }
  }
}
