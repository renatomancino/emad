import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/notifica.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/modelli/visita.dart';
import 'package:cenato/presentation/paziente/visite_page.dart';

/// Schede "[MC] Prenotazione e annullamento della visita (paziente)" e
/// "[MC] Avvisi sulle visite" (UC_GV_2, UC_GV_4, RF_GV_5, RF_GV_8, RF_GV_9).
void main() {
  // Lunedì 14/12/2026, le 09:00 a Roma (08:00 UTC).
  final adesso = DateTime.utc(2026, 12, 14, 8);
  DateTime roma(int giorno, int ora, [int min = 0]) =>
      DateTime.utc(2026, 12, giorno, ora - 1, min);

  const orario = DisponibilitaSettimanale(
    durataMin: 60,
    fasce: [FasciaOraria(giorno: 1, inizioMin: 9 * 60, fineMin: 13 * 60)],
  );
  final finestraAperta = FinestraPrenotazione.date(
    DateTime(2026, 12, 14),
    DateTime(2026, 12, 28),
  );

  Future<DipendenzeFinte> monta(
    WidgetTester tester, {
    FinestraPrenotazione? finestra,
    void Function(DipendenzeFinte)? prepara,
  }) async {
    tester.view.physicalSize = const Size(390, 1800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
    finte.agenda.adesso = () => adesso;
    finte.agenda.impostaDisponibilita(orario);
    if (finestra != null) finte.agenda.impostaFinestra('p1', finestra);
    prepara?.call(finte);
    await tester.pumpWidget(
      MaterialApp(
        theme: temaCenato(),
        home: VisitePage(dip: finte.dip, adesso: () => adesso),
      ),
    );
    await tester.pumpAndSettle();
    return finte;
  }

  Finder slot(DateTime inizio) =>
      find.byKey(Key('slot-${inizio.millisecondsSinceEpoch}'));

  group('Prenotazione (UC_GV_4, RF_GV_8)', () {
    testWidgets('finestra aperta: slot per giorno e conferma immediata', (
      tester,
    ) async {
      final f = await monta(tester, finestra: finestraAperta);
      expect(find.byKey(const Key('prenota')), findsOneWidget);
      // Oggi alle 09:00 restano 10:00-12:00; il 21 e il 28 tutti e 4.
      expect(slot(roma(14, 9)), findsNothing);
      expect(slot(roma(14, 10)), findsOneWidget);
      expect(slot(roma(21, 9)), findsOneWidget);
      expect(slot(roma(28, 12)), findsOneWidget);

      await tester.tap(slot(roma(21, 10)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dialogo-prenota')), findsOneWidget);
      await tester.tap(find.byKey(const Key('conferma-prenota')));
      await tester.pumpAndSettle();

      expect(find.text('Visita prenotata.'), findsOneWidget);
      expect(find.byKey(const Key('prossima-visita-card')), findsOneWidget);
      expect(find.text('Prenotata da te'), findsOneWidget);
      // Una sola visita futura: la sezione di prenotazione sparisce.
      expect(find.byKey(const Key('prenota')), findsNothing);
      expect(f.agenda.tutte.single.stato, StatoVisita.prenotata);
      expect(f.agenda.tutte.single.inizio.toUtc(), roma(21, 10));
      // Il nutrizionista riceve un avviso generico con data e ora.
      final avvisi = f.notifiche.tutte(Ruolo.nutrizionista);
      expect(avvisi.map((n) => n.tipo), [TipoNotifica.visitaPrenotata]);
      expect(avvisi.single.titolo, contains('21/12 alle 10:00'));
    });

    testWidgets('slot preso nel frattempo: messaggio e slot ricaricati', (
      tester,
    ) async {
      final f = await monta(tester, finestra: finestraAperta);
      // Un altro paziente prende le 10:00 del 21 mentre questo guarda.
      f.agenda.occupatiDaAltri.add(Intervallo(roma(21, 10), roma(21, 11)));
      await tester.tap(slot(roma(21, 10)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conferma-prenota')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('messaggio-errore')), findsOneWidget);
      expect(find.textContaining('non è più disponibile'), findsWidgets);
      // Si resta nella prenotazione, senza la visita, e lo slot non c'è più.
      expect(find.byKey(const Key('prenota')), findsOneWidget);
      expect(slot(roma(21, 10)), findsNothing);
      expect(slot(roma(21, 11)), findsOneWidget);
      expect(f.agenda.tutte, isEmpty);
    });

    testWidgets('senza finestra: "contatta il tuo nutrizionista"', (
      tester,
    ) async {
      await monta(tester);
      expect(find.byKey(const Key('prenota')), findsNothing);
      expect(
        find.textContaining('Contatta il tuo nutrizionista'),
        findsOneWidget,
      );
    });

    testWidgets('finestra non ancora aperta: la data di apertura', (
      tester,
    ) async {
      await monta(
        tester,
        finestra: FinestraPrenotazione.date(
          DateTime(2027, 1, 11),
          DateTime(2027, 1, 25),
        ),
      );
      expect(find.byKey(const Key('prenota')), findsNothing);
      expect(
        find.textContaining('La prenotazione si aprirà il Lunedì 11 gennaio'),
        findsOneWidget,
      );
    });

    testWidgets('finestra chiusa: non si prenota', (tester) async {
      await monta(
        tester,
        finestra: FinestraPrenotazione.date(
          DateTime(2026, 11, 1),
          DateTime(2026, 11, 15),
        ),
      );
      expect(find.byKey(const Key('prenota')), findsNothing);
      expect(find.textContaining('chiusa'), findsOneWidget);
    });

    testWidgets('finestra senza orari liberi: lo dice', (tester) async {
      await monta(
        tester,
        finestra: finestraAperta,
        // Lunedì già tutto occupato dopo le 09:00 e nessun altro slot.
        prepara: (f) =>
            f.agenda.impostaDisponibilita(const DisponibilitaSettimanale()),
      );
      expect(find.byKey(const Key('nessuno-slot')), findsOneWidget);
    });

    testWidgets('errore di rete: "Riprova" e poi la schermata', (tester) async {
      final f = await monta(
        tester,
        finestra: finestraAperta,
        prepara: (f) => f.agenda.nonRaggiungibile = true,
      );
      expect(find.text('Riprova'), findsOneWidget);
      f.agenda.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prenota')), findsOneWidget);
    });
  });

  group('Prossima visita, annullamento e spostamento (RF_GV_9)', () {
    testWidgets('annulla con almeno 24 ore: lo slot torna libero', (
      tester,
    ) async {
      final f = await monta(
        tester,
        finestra: finestraAperta,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(21, 10)),
      );
      expect(find.byKey(const Key('prossima-visita-card')), findsOneWidget);
      expect(find.text('Fissata dal nutrizionista'), findsOneWidget);
      expect(find.byKey(const Key('prenota')), findsNothing);
      await tester.tap(find.byKey(const Key('annulla-visita')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conferma-annulla')));
      await tester.pumpAndSettle();

      expect(f.agenda.tutte.single.stato, StatoVisita.annullata);
      expect(find.text('Visita annullata.'), findsOneWidget);
      // Senza visita futura si può prenotare di nuovo, anche lo stesso slot.
      expect(find.byKey(const Key('prenota')), findsOneWidget);
      expect(slot(roma(21, 10)), findsOneWidget);
      // E la visita è nello storico, annullata.
      expect(find.text('Annullata'), findsOneWidget);
      final avvisi = f.notifiche.tutte(Ruolo.nutrizionista);
      expect(avvisi.map((n) => n.tipo), [TipoNotifica.visitaAnnullata]);
    });

    testWidgets(
      'meno di 24 ore: nessun pulsante, si contatta il nutrizionista',
      (tester) async {
        final f = await monta(
          tester,
          finestra: finestraAperta,
          // Domani alle 08:00: mancano 23 ore.
          prepara: (f) =>
              f.agenda.precarica(pazienteId: 'p1', inizio: roma(15, 8)),
        );
        expect(find.byKey(const Key('annulla-visita')), findsNothing);
        expect(find.byKey(const Key('sposta-visita')), findsNothing);
        expect(find.byKey(const Key('oltre-termine')), findsOneWidget);
        expect(
          find.textContaining('Contatta il tuo nutrizionista'),
          findsOneWidget,
        );
        expect(f.agenda.tutte.single.stato, StatoVisita.fissata);
      },
    );

    testWidgets('esattamente 24 ore prima si può ancora annullare', (
      tester,
    ) async {
      await monta(
        tester,
        finestra: finestraAperta,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(15, 9)),
      );
      expect(find.byKey(const Key('annulla-visita')), findsOneWidget);
    });

    testWidgets('sposta in un altro slot libero della finestra', (
      tester,
    ) async {
      final f = await monta(
        tester,
        finestra: finestraAperta,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(21, 10)),
      );
      await tester.tap(find.byKey(const Key('sposta-visita')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sposta-sheet')), findsOneWidget);
      await tester.tap(
        find.byKey(Key('nuovo-slot-${roma(28, 11).millisecondsSinceEpoch}')),
      );
      await tester.pumpAndSettle();
      expect(f.agenda.tutte.single.inizio.toUtc(), roma(28, 11));
      expect(f.agenda.tutte.single.stato, StatoVisita.fissata);
      expect(find.text('Visita spostata.'), findsOneWidget);
      final avvisi = f.notifiche.tutte(Ruolo.nutrizionista);
      expect(avvisi.map((n) => n.tipo), [TipoNotifica.visitaSpostata]);
    });

    testWidgets('visite passate: svolte e annullate nello storico', (
      tester,
    ) async {
      await monta(
        tester,
        finestra: finestraAperta,
        prepara: (f) {
          f.agenda.precarica(
            pazienteId: 'p1',
            inizio: roma(7, 10),
            stato: StatoVisita.svolta,
          );
          f.agenda.precarica(
            pazienteId: 'p1',
            inizio: roma(1, 10),
            stato: StatoVisita.annullata,
          );
        },
      );
      expect(find.text('Svolta'), findsOneWidget);
      expect(find.text('Annullata'), findsOneWidget);
      expect(find.byKey(const Key('nessuna-visita-passata')), findsNothing);
    });

    testWidgets('nessuna visita passata: stato vuoto', (tester) async {
      await monta(tester);
      expect(find.byKey(const Key('nessuna-visita-passata')), findsOneWidget);
    });
  });
}
