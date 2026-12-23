import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/router/rotte.dart';
import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/aggiorna_notifiche.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/notifica.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/modelli/visita.dart';
import 'package:cenato/domain/regole/notifiche.dart';
import 'package:cenato/presentation/comuni/notifiche_page.dart';

/// Scheda "[MC] Avvisi sulle visite e collegamento con scheda cliente"
/// (RF_GN_4, RF_GN_5, UC_GV_1, UC_GV_2): avvisi per evento senza doppioni,
/// promemoria locale riprogrammato, destinazioni delle notifiche.
void main() {
  // Lunedì 14/12/2026, le 09:00 a Roma (08:00 UTC).
  final adesso = DateTime.utc(2026, 12, 14, 8);
  DateTime roma(int giorno, int ora, [int min = 0]) =>
      DateTime.utc(2026, 12, giorno, ora - 1, min);

  const orario = DisponibilitaSettimanale(
    durataMin: 60,
    fasce: [FasciaOraria(giorno: 1, inizioMin: 9 * 60, fineMin: 13 * 60)],
  );

  DipendenzeFinte nuovo(Ruolo ruolo) {
    final f = DipendenzeFinte(ruolo: ruolo);
    f.agenda.adesso = () => adesso;
    f.notifiche.adesso = () => adesso;
    f.agenda.impostaDisponibilita(orario);
    f.agenda.impostaFinestra(
      'p1',
      FinestraPrenotazione.date(DateTime(2026, 12, 14), DateTime(2026, 12, 28)),
    );
    return f;
  }

  List<TipoNotifica> tipi(DipendenzeFinte f, Ruolo per) => [
    for (final n in f.notifiche.tutte(per)) n.tipo,
  ];

  group('Avvisi per evento (RF_GN_5)', () {
    test(
      'il nutrizionista fissa, sposta e annulla: tre avvisi al paziente',
      () async {
        final f = nuovo(Ruolo.nutrizionista);
        final v = await f.agenda.fissa(pazienteId: 'p1', inizio: roma(21, 10));
        await f.agenda.sposta(v.id, roma(21, 11));
        await f.agenda.annulla(v.id);
        expect(tipi(f, Ruolo.paziente), [
          TipoNotifica.visitaFissata,
          TipoNotifica.visitaSpostata,
          TipoNotifica.visitaAnnullata,
        ]);
        expect(tipi(f, Ruolo.nutrizionista), isEmpty);
      },
    );

    test(
      'il paziente prenota e annulla: due avvisi al nutrizionista',
      () async {
        final f = nuovo(Ruolo.paziente);
        final v = await f.agenda.prenota(roma(21, 10));
        await f.agenda.annullaMia(v.id);
        expect(tipi(f, Ruolo.nutrizionista), [
          TipoNotifica.visitaPrenotata,
          TipoNotifica.visitaAnnullata,
        ]);
        expect(tipi(f, Ruolo.paziente), isEmpty);
      },
    );

    test(
      'testi generici: solo data e ora, nessun nome né dato sanitario',
      () async {
        final f = nuovo(Ruolo.nutrizionista);
        await f.agenda.fissa(pazienteId: 'p1', inizio: roma(21, 10));
        final n = f.notifiche.tutte(Ruolo.paziente).single;
        expect(n.titolo, contains('21/12 alle 10:00'));
        expect(n.titolo, isNot(contains('Marco')));
      },
    );

    test('finestra aperta: un solo avviso, non ripetuto', () async {
      final f = nuovo(Ruolo.paziente);
      expect(await f.agenda.avvisiFinestra(), 1);
      expect(await f.agenda.avvisiFinestra(), 0);
      expect(tipi(f, Ruolo.paziente), [TipoNotifica.finestraPrenotazione]);
    });

    test('con una visita già fissata non serve avvisare', () async {
      final f = nuovo(Ruolo.paziente);
      f.agenda.precarica(pazienteId: 'p1', inizio: roma(21, 10));
      expect(await f.agenda.avvisiFinestra(), 0);
    });

    test('finestra non ancora aperta: nessun avviso', () async {
      final f = nuovo(Ruolo.paziente);
      f.agenda.impostaFinestra(
        'p1',
        FinestraPrenotazione.date(DateTime(2027, 1, 11), DateTime(2027, 1, 25)),
      );
      expect(await f.agenda.avvisiFinestra(), 0);
    });
  });

  group('Promemoria locale della visita (RF_GN_4)', () {
    test('si programma 24 ore prima, si riprogramma e si toglie', () async {
      final f = nuovo(Ruolo.paziente);
      final agg = AggiornaNotifiche(f.dip, adesso: () => adesso);
      final locali = f.promemoria;

      await agg.paziente();
      expect(locali.programmati[idPromemoriaVisita], isNull);

      // Prenota: il promemoria è 24 ore prima, con l'ora di Roma.
      final v = await f.agenda.prenota(roma(21, 10));
      await agg.paziente();
      final p = locali.programmati[idPromemoriaVisita]!;
      expect(p.quando.toUtc(), roma(20, 10));
      expect(p.testo, contains('10:00'));

      // Sposta: si riprogramma.
      await f.agenda.spostaMia(v.id, roma(21, 12));
      await agg.paziente();
      expect(
        locali.programmati[idPromemoriaVisita]!.quando.toUtc(),
        roma(20, 12),
      );
      expect(locali.programmati[idPromemoriaVisita]!.testo, contains('12:00'));

      // Annulla: si toglie.
      await f.agenda.annullaMia(v.id);
      await agg.paziente();
      expect(locali.programmati[idPromemoriaVisita], isNull);
    });

    test('promemoria spento nelle preferenze: niente', () async {
      final f = nuovo(Ruolo.paziente);
      f.agenda.precarica(pazienteId: 'p1', inizio: roma(21, 10));
      await f.notifiche.salvaPreferenze(
        const PreferenzeNotifiche(promemoriaVisite: false),
      );
      await AggiornaNotifiche(f.dip, adesso: () => adesso).paziente();
      expect(f.promemoria.programmati[idPromemoriaVisita], isNull);
    });

    test('all\'avvio: l\'avviso della finestra arriva sul telefono', () async {
      final f = nuovo(Ruolo.paziente);
      await AggiornaNotifiche(f.dip, adesso: () => adesso).paziente();
      expect(tipi(f, Ruolo.paziente), [TipoNotifica.finestraPrenotazione]);
      expect(f.promemoria.mostrate, hasLength(1));
    });

    test(
      'il testo del promemoria usa l\'ora di Roma, non quella del telefono',
      () {
        // 9:30 UTC = 10:30 a Roma in inverno.
        final p = promemoriaVisita(
          inizioVisita: DateTime.utc(2026, 12, 21, 9, 30),
          preferenze: const PreferenzeNotifiche(),
          adesso: adesso,
        )!;
        expect(p.testo, contains('10:30'));
      },
    );
  });

  group('Elenco notifiche: destinazione al tocco', () {
    Future<List<String>> tocca(
      WidgetTester tester, {
      required bool nutrizionista,
      required TipoNotifica tipo,
    }) async {
      tester.view.physicalSize = const Size(390, 1200) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final f = nuovo(nutrizionista ? Ruolo.nutrizionista : Ruolo.paziente);
      f.notifiche.aggiungi(
        nutrizionista ? Ruolo.nutrizionista : Ruolo.paziente,
        tipo,
        'Avviso di prova',
        riferimento: {'paziente_id': 'p1'},
      );
      final aperte = <String>[];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => NotifichePage(
              repository: f.notifiche,
              perNutrizionista: nutrizionista,
            ),
          ),
          GoRoute(
            path: '/:resto(.*)',
            builder: (_, stato) {
              aperte.add(stato.uri.path);
              return const Scaffold(body: Text('ALTRA'));
            },
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(theme: temaCenato(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Avviso di prova'));
      await tester.pumpAndSettle();
      return aperte;
    }

    testWidgets(
      'visita prenotata dal paziente: il nutrizionista va al calendario',
      (tester) async {
        final aperte = await tocca(
          tester,
          nutrizionista: true,
          tipo: TipoNotifica.visitaPrenotata,
        );
        expect(aperte.last, Rotte.nutCalendario);
      },
    );

    testWidgets('avviso di inattività: il nutrizionista va alla scheda', (
      tester,
    ) async {
      final aperte = await tocca(
        tester,
        nutrizionista: true,
        tipo: TipoNotifica.inattivita,
      );
      expect(aperte.last, Rotte.nutDettaglio('p1'));
    });

    testWidgets('visita fissata dal nutrizionista: il paziente va a Visite', (
      tester,
    ) async {
      final aperte = await tocca(
        tester,
        nutrizionista: false,
        tipo: TipoNotifica.visitaFissata,
      );
      expect(aperte.last, Rotte.pazienteVisite);
    });
  });
}
