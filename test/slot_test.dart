import 'package:flutter_test/flutter_test.dart';

import 'package:cenato/domain/modelli/visita.dart';
import 'package:cenato/domain/regole/fuso_agenda.dart';
import 'package:cenato/domain/regole/slot.dart';

/// Scheda "[RM] Disponibilità del nutrizionista e finestra di prenotazione"
/// (UC_GV_3, SC_GV_3, RF_GV_6, RNF_A_6): generazione degli slot liberi.
void main() {
  // Lunedì 14 dicembre 2026.
  final lunedi = DateTime(2026, 12, 14);

  FasciaOraria fascia(int giorno, String da, String a) => FasciaOraria(
    giorno: giorno,
    inizioMin: _min(da),
    fineMin: _min(a),
  );

  /// Orari di Roma degli slot, "HH:MM".
  List<String> orari(Iterable<Slot> slot) => [
    for (final s in slot)
      '${inRoma(s.inizio).hour.toString().padLeft(2, '0')}:'
          '${inRoma(s.inizio).minute.toString().padLeft(2, '0')}',
  ];

  /// Disponibilità di Giulia (SC_GV_3): lunedì e giovedì 14-19, martedì 9-13,
  /// visite da 45 minuti.
  final giulia = DisponibilitaSettimanale(
    durataMin: 45,
    fasce: [
      fascia(1, '14:00', '19:00'),
      fascia(2, '09:00', '13:00'),
      fascia(4, '14:00', '19:00'),
    ],
  );

  group('generaSlot', () {
    test('SC_GV_3: lunedì 14-19 con visite da 45 minuti', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: lunedi,
        a: lunedi,
      );
      // L'ultimo slot incompleto (18:30-19:15) non esiste.
      expect(orari(s), [
        '14:00',
        '14:45',
        '15:30',
        '16:15',
        '17:00',
        '17:45',
      ]);
      expect(s.first.fine.difference(s.first.inizio).inMinutes, 45);
    });

    test('martedì 9-13: 5 slot, l\'ultimo parte alle 12:00', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: DateTime(2026, 12, 15),
        a: DateTime(2026, 12, 15),
      );
      expect(orari(s), ['09:00', '09:45', '10:30', '11:15', '12:00']);
    });

    test('giorni senza disponibilità non hanno slot', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: DateTime(2026, 12, 16), // mercoledì
        a: DateTime(2026, 12, 16),
      );
      expect(s, isEmpty);
    });

    test('più fasce nello stesso giorno, ordinate', () {
      final d = DisponibilitaSettimanale(
        durataMin: 30,
        fasce: [fascia(1, '15:00', '16:00'), fascia(1, '09:00', '10:00')],
      );
      final s = generaSlot(
        disponibilita: d,
        occupati: const [],
        da: lunedi,
        a: lunedi,
      );
      expect(orari(s), ['09:00', '09:30', '15:00', '15:30']);
    });

    test('su una settimana: 6 + 5 + 6 slot (lun, mar, gio)', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: lunedi,
        a: DateTime(2026, 12, 20),
      );
      expect(s, hasLength(17));
      for (var i = 1; i < s.length; i++) {
        expect(s[i].inizio.isAfter(s[i - 1].inizio), isTrue);
      }
    });

    test('esclude le visite già occupate (anche in parte sovrapposte)', () {
      final occupati = [
        // 14:45-15:30 occupato esattamente
        Intervallo(
          istanteRoma(2026, 12, 14, 14, 45)!,
          istanteRoma(2026, 12, 14, 15, 30)!,
        ),
        // 16:30-17:15 occupato: tocca gli slot 16:15 e 17:00
        Intervallo(
          istanteRoma(2026, 12, 14, 16, 30)!,
          istanteRoma(2026, 12, 14, 17, 15)!,
        ),
      ];
      final s = generaSlot(
        disponibilita: giulia,
        occupati: occupati,
        da: lunedi,
        a: lunedi,
      );
      expect(orari(s), ['14:00', '15:30', '17:45']);
    });

    test('slot contigui a una visita restano liberi (estremi che si toccano)', () {
      final occupati = [
        Intervallo(
          istanteRoma(2026, 12, 14, 14, 45)!,
          istanteRoma(2026, 12, 14, 15, 30)!,
        ),
      ];
      final s = generaSlot(
        disponibilita: giulia,
        occupati: occupati,
        da: lunedi,
        a: lunedi,
      );
      expect(orari(s), contains('14:00'));
      expect(orari(s), contains('15:30'));
      expect(orari(s), isNot(contains('14:45')));
    });

    test('con "adesso" scarta gli slot già iniziati', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: lunedi,
        a: lunedi,
        adesso: istanteRoma(2026, 12, 14, 15, 30),
      );
      expect(orari(s), ['16:15', '17:00', '17:45']);
    });

    test('fascia più corta della durata: nessuno slot', () {
      final d = DisponibilitaSettimanale(
        durataMin: 60,
        fasce: [fascia(1, '09:00', '09:45')],
      );
      expect(
        generaSlot(
          disponibilita: d,
          occupati: const [],
          da: lunedi,
          a: lunedi,
        ),
        isEmpty,
      );
    });

    test('nessuna disponibilità: nessuno slot (UC_GV_3, flusso 4.1)', () {
      expect(
        generaSlot(
          disponibilita: const DisponibilitaSettimanale(),
          occupati: const [],
          da: lunedi,
          a: DateTime(2026, 12, 31),
        ),
        isEmpty,
      );
    });

    test('ora legale (domenica 28 marzo 2027): niente slot alle 02:30 che non esistono', () {
      final d = DisponibilitaSettimanale(
        durataMin: 60,
        fasce: [fascia(7, '01:00', '05:00')],
      );
      final s = generaSlot(
        disponibilita: d,
        occupati: const [],
        da: DateTime(2027, 3, 28),
        a: DateTime(2027, 3, 28),
      );
      expect(orari(s), ['01:00', '03:00', '04:00']);
      // 01:00 CET = 00:00 UTC, 03:00 CEST = 01:00 UTC: uno slot dopo l'altro.
      expect(s[0].inizio.toUtc().hour, 0);
      expect(s[1].inizio.toUtc().hour, 1);
    });

    test('ora solare (domenica 25 ottobre 2026): ogni ora locale una sola volta', () {
      final d = DisponibilitaSettimanale(
        durataMin: 60,
        fasce: [fascia(7, '01:00', '05:00')],
      );
      final s = generaSlot(
        disponibilita: d,
        occupati: const [],
        da: DateTime(2026, 10, 25),
        a: DateTime(2026, 10, 25),
      );
      expect(orari(s), ['01:00', '02:00', '03:00', '04:00']);
      expect({for (final x in s) x.inizio}, hasLength(4));
    });

    test('il fuso del telefono non conta: gli orari sono sempre di Roma', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: lunedi,
        a: lunedi,
      );
      // 14:00 a Roma a dicembre = 13:00 UTC.
      expect(s.first.inizio.toUtc().hour, 13);
    });
  });

  group('raggruppaPerGiorno', () {
    test('raggruppa gli slot per giorno di Roma', () {
      final s = generaSlot(
        disponibilita: giulia,
        occupati: const [],
        da: lunedi,
        a: DateTime(2026, 12, 15),
      );
      final g = raggruppaPerGiorno(s);
      expect(g.keys.toList(), [DateTime(2026, 12, 14), DateTime(2026, 12, 15)]);
      expect(g[DateTime(2026, 12, 14)], hasLength(6));
      expect(g[DateTime(2026, 12, 15)], hasLength(5));
    });
  });

  group('validaFasce (UC_GV_3)', () {
    test('fasce valide', () {
      expect(validaFasce(giulia.fasce), isNull);
    });
    test('ora di fine precedente all\'inizio: rifiutata', () {
      expect(validaFasce([fascia(1, '16:00', '14:00')]), isNotNull);
    });
    test('fine uguale all\'inizio: rifiutata', () {
      expect(validaFasce([fascia(1, '14:00', '14:00')]), isNotNull);
    });
    test('fasce sovrapposte nello stesso giorno: rifiutate', () {
      expect(
        validaFasce([fascia(1, '14:00', '16:00'), fascia(1, '15:00', '18:00')]),
        contains('sovrapporsi'),
      );
    });
    test('fasce contigue o in giorni diversi: ok', () {
      expect(
        validaFasce([
          fascia(1, '14:00', '16:00'),
          fascia(1, '16:00', '18:00'),
          fascia(2, '15:00', '17:00'),
        ]),
        isNull,
      );
    });
  });

  test('slotInFascia: l\'ultimo slot incompleto non conta', () {
    expect(slotInFascia(fascia(1, '14:00', '19:00'), 45), 6);
    expect(slotInFascia(fascia(1, '09:00', '09:30'), 45), 0);
  });
}

int _min(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}
