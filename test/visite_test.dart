import 'package:flutter_test/flutter_test.dart';

import 'package:cenato/domain/modelli/visita.dart';
import 'package:cenato/domain/regole/fuso_agenda.dart';
import 'package:cenato/domain/regole/visite.dart';

/// Regole delle visite (UC_GV_1-UC_GV_4, SCD_2, RF_GV_7, RF_GV_9).
void main() {
  final adesso = DateTime.utc(2026, 12, 14, 10); // lunedì 14/12, 11:00 a Roma

  Visita visita({
    required DateTime inizio,
    StatoVisita stato = StatoVisita.prenotata,
    int durata = 45,
    String id = 'v',
  }) => Visita(
    id: id,
    pazienteId: 'p1',
    inizio: inizio,
    durataMin: durata,
    stato: stato,
    origine: OrigineVisita.paziente,
  );

  group('transizioni di stato (SCD_2)', () {
    test('da Fissata e da Prenotata: annullata, svolta, spostata', () {
      for (final da in [StatoVisita.fissata, StatoVisita.prenotata]) {
        expect(transizioneConsentita(da, StatoVisita.annullata), isTrue);
        expect(transizioneConsentita(da, StatoVisita.svolta), isTrue);
        expect(transizioneConsentita(da, StatoVisita.fissata), isTrue);
      }
    });
    test('Fissata non diventa Prenotata', () {
      expect(
        transizioneConsentita(StatoVisita.fissata, StatoVisita.prenotata),
        isFalse,
      );
    });
    test('Annullata e Svolta sono stati finali', () {
      for (final da in [StatoVisita.annullata, StatoVisita.svolta]) {
        for (final a in StatoVisita.values) {
          expect(transizioneConsentita(da, a), isFalse, reason: '$da -> $a');
        }
      }
    });
    test('il nutrizionista che sposta una Prenotata la rende Fissata', () {
      expect(
        statoDopoSpostamentoDelNutrizionista(StatoVisita.prenotata),
        StatoVisita.fissata,
      );
      expect(
        statoDopoSpostamentoDelNutrizionista(StatoVisita.fissata),
        StatoVisita.fissata,
      );
    });
  });

  group('termine delle 24 ore (RF_GV_9)', () {
    test('oltre 24 ore: il paziente può annullare o spostare', () {
      final v = visita(inizio: adesso.add(const Duration(hours: 25)));
      expect(pazientePuoModificare(v, adesso), isTrue);
    });
    test('esattamente 24 ore: ancora consentito', () {
      final v = visita(inizio: adesso.add(const Duration(hours: 24)));
      expect(pazientePuoModificare(v, adesso), isTrue);
    });
    test('sotto le 24 ore: bloccato', () {
      final v = visita(inizio: adesso.add(const Duration(hours: 23, minutes: 59)));
      expect(pazientePuoModificare(v, adesso), isFalse);
    });
    test('una visita già annullata non si modifica', () {
      final v = visita(
        inizio: adesso.add(const Duration(days: 3)),
        stato: StatoVisita.annullata,
      );
      expect(pazientePuoModificare(v, adesso), isFalse);
    });
  });

  group('svolta (SCD_2)', () {
    test('una visita futura non si segna svolta', () {
      final v = visita(inizio: adesso.add(const Duration(hours: 1)));
      expect(puoSegnareSvolta(v, adesso), isFalse);
    });
    test('una visita già iniziata sì', () {
      final v = visita(inizio: adesso.subtract(const Duration(minutes: 10)));
      expect(puoSegnareSvolta(v, adesso), isTrue);
      expect(daSegnareSvolta(v, adesso), isFalse); // ancora in corso
    });
    test('una visita finita diventa Svolta da sola', () {
      final v = visita(inizio: adesso.subtract(const Duration(hours: 2)));
      expect(daSegnareSvolta(v, adesso), isTrue);
    });
  });

  group('prossima e ultima visita (RF_GV_3)', () {
    final futura1 = visita(
      id: 'f1',
      inizio: adesso.add(const Duration(days: 5)),
    );
    final futura2 = visita(
      id: 'f2',
      inizio: adesso.add(const Duration(days: 9)),
    );
    final passata1 = visita(
      id: 'p1',
      inizio: adesso.subtract(const Duration(days: 30)),
      stato: StatoVisita.svolta,
    );
    final passata2 = visita(
      id: 'p2',
      inizio: adesso.subtract(const Duration(days: 3)),
      stato: StatoVisita.svolta,
    );
    final annullataRecente = visita(
      id: 'a',
      inizio: adesso.subtract(const Duration(days: 1)),
      stato: StatoVisita.annullata,
    );
    final annullataFutura = visita(
      id: 'af',
      inizio: adesso.add(const Duration(days: 1)),
      stato: StatoVisita.annullata,
    );

    test('la prossima è la futura attiva più vicina', () {
      expect(
        prossimaVisita([futura2, futura1, passata1, annullataFutura], adesso)?.id,
        'f1',
      );
    });
    test('senza visite future: nessuna prossima', () {
      expect(prossimaVisita([passata1, annullataFutura], adesso), isNull);
    });
    test('l\'ultima è la più recente già passata e non annullata', () {
      expect(
        ultimaVisita([passata1, passata2, annullataRecente, futura1], adesso)?.id,
        'p2',
      );
    });
    test('senza visite passate: nessuna ultima', () {
      expect(ultimaVisita([futura1, annullataRecente], adesso), isNull);
    });
  });

  group('finestra di prenotazione (RF_GV_7)', () {
    test('predefinita: 4 settimane dopo l\'ultima visita, per 2 settimane', () {
      final ultima = istanteRoma(2026, 12, 1, 10, 30)!;
      final f = finestraPredefinita(ultimaVisita: ultima, oggi: DateTime(2026, 12, 14));
      expect(f.dal, DateTime(2026, 12, 29));
      expect(f.al, DateTime(2027, 1, 12));
    });
    test('senza visite precedenti si apre oggi', () {
      final f = finestraPredefinita(oggi: DateTime(2026, 12, 14));
      expect(f.dal, DateTime(2026, 12, 14));
      expect(f.al, DateTime(2026, 12, 28));
    });
    test('fine prima dell\'inizio: rifiutata', () {
      expect(
        validaFinestra(
          FinestraPrenotazione(dal: DateTime(2026, 12, 20), al: DateTime(2026, 12, 10)),
        ),
        isNotNull,
      );
      expect(
        validaFinestra(
          FinestraPrenotazione(dal: DateTime(2026, 12, 10), al: DateTime(2026, 12, 10)),
        ),
        isNull,
      );
    });

    final f = FinestraPrenotazione(
      dal: DateTime(2026, 12, 15),
      al: DateTime(2026, 12, 20),
    );
    test('stato: non impostata, non ancora aperta, aperta, chiusa', () {
      expect(statoFinestra(null, adesso), StatoFinestra.nonImpostata);
      expect(statoFinestra(f, adesso), StatoFinestra.nonAncoraAperta);
      expect(
        statoFinestra(f, DateTime.utc(2026, 12, 15, 9)),
        StatoFinestra.aperta,
      );
      // L'ultimo giorno è ancora incluso (ora di Roma).
      expect(
        statoFinestra(f, DateTime.utc(2026, 12, 20, 22, 30)),
        StatoFinestra.aperta,
      );
      expect(
        statoFinestra(f, DateTime.utc(2026, 12, 20, 23, 30)),
        StatoFinestra.chiusa,
      );
    });
    test('puoPrenotare: serve finestra aperta e nessuna visita futura', () {
      final dentro = DateTime.utc(2026, 12, 16, 9);
      expect(puoPrenotare(finestra: f, visite: const [], adesso: dentro), isTrue);
      expect(puoPrenotare(finestra: f, visite: const [], adesso: adesso), isFalse);
      expect(puoPrenotare(finestra: null, visite: const [], adesso: dentro), isFalse);
      expect(
        puoPrenotare(
          finestra: f,
          visite: [visita(inizio: dentro.add(const Duration(days: 3)))],
          adesso: dentro,
        ),
        isFalse,
      );
      expect(
        puoPrenotare(
          finestra: f,
          visite: [
            visita(
              inizio: dentro.add(const Duration(days: 3)),
              stato: StatoVisita.annullata,
            ),
          ],
          adesso: dentro,
        ),
        isTrue,
      );
    });
  });

  test('testoQuandoVisita: data e ora di Roma', () {
    expect(
      testoQuandoVisita(DateTime.utc(2027, 1, 14, 13, 30)),
      '14/01 alle 14:30',
    );
    expect(
      testoQuandoVisita(DateTime.utc(2026, 7, 2, 7, 5)),
      '02/07 alle 09:05',
    );
  });
}
