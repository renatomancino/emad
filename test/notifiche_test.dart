import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/aggiorna_notifiche.dart';
import 'package:cenato/data/finto/dashboard_finta.dart';
import 'package:cenato/data/finto/dieta_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/notifica.dart';
import 'package:cenato/domain/modelli/piano_alimentare.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/regole/notifiche.dart';
import 'package:cenato/domain/repository/promemoria_locali.dart';
import 'package:cenato/presentation/comuni/notifiche_page.dart';
import 'package:cenato/presentation/comuni/stati_view.dart';
import 'package:cenato/presentation/paziente/promemoria_page.dart';

/// Scheda "[MC] Promemoria e notifiche (paziente e nutrizionista)": UC_GN_1,
/// UC_GN_2, SC_GN_1, RF_GN_1-RF_GN_4, RF_GN_6, RNF_IN_2. Calcolo degli orari
/// e della soglia "senza check-in", repository e schermate con i finti.

/// Lunedì 23/11/2026, 7:00.
final _lunedi7 = DateTime(2026, 11, 23, 7);

PianoAlimentare _piano({DateTime? inizio}) => PianoAlimentare(
  dataInizio: inizio ?? DateTime(2026, 11, 1),
  giorni: [
    for (var g = 1; g <= 7; g++)
      GiornoPiano(
        giornoSettimana: g,
        pasti: [
          PastoPiano(chiave: 'col-$g', tipo: TipoPasto.colazione),
          PastoPiano(chiave: 'spu-$g', tipo: TipoPasto.spuntino),
          PastoPiano(chiave: 'pra-$g', tipo: TipoPasto.pranzo),
          // Merenda solo nel fine settimana.
          if (g >= 6) PastoPiano(chiave: 'mer-$g', tipo: TipoPasto.merenda),
          PastoPiano(chiave: 'cen-$g', tipo: TipoPasto.cena),
        ],
      ),
  ],
);

void main() {
  group('Orari dei promemoria dei pasti (RF_GN_1, SC_GN_1)', () {
    test('orari predefiniti per tipo di pasto', () {
      final g = DateTime(2026, 11, 23);
      expect(
        orarioPromemoria(g, TipoPasto.colazione),
        DateTime(2026, 11, 23, 8),
      );
      expect(
        orarioPromemoria(g, TipoPasto.spuntino),
        DateTime(2026, 11, 23, 11),
      );
      expect(orarioPromemoria(g, TipoPasto.pranzo), DateTime(2026, 11, 23, 13));
      expect(
        orarioPromemoria(g, TipoPasto.merenda),
        DateTime(2026, 11, 23, 17),
      );
      expect(orarioPromemoria(g, TipoPasto.cena), DateTime(2026, 11, 23, 20));
    });

    test('7 giorni dei pasti del piano, in ordine, id unici', () {
      final p = promemoriaPasti(
        piano: _piano(),
        preferenze: const PreferenzeNotifiche(),
        adesso: _lunedi7,
      );
      // 5 giorni feriali x 4 pasti + sabato e domenica x 5.
      expect(p, hasLength(5 * 4 + 2 * 5));
      expect(p.first.quando, DateTime(2026, 11, 23, 8));
      expect(p.last.quando, DateTime(2026, 11, 29, 20));
      expect(p.map((e) => e.id).toSet(), hasLength(p.length));
      for (var i = 1; i < p.length; i++) {
        expect(p[i].quando.isAfter(p[i - 1].quando), isTrue);
      }
      // La merenda c'è solo dove il piano la prevede (sabato 28).
      final merende = p.where((e) => e.testo.contains('merenda'));
      expect(merende.map((e) => e.quando.weekday).toSet(), {6, 7});
    });

    test('orari già passati e pasti già segnati oggi: niente promemoria', () {
      final p = promemoriaPasti(
        piano: _piano(),
        preferenze: const PreferenzeNotifiche(),
        adesso: DateTime(2026, 11, 23, 12, 30),
        pastiSegnatiOggi: pastiSegnati([
          CheckIn(
            pastoId: 'cen-1',
            data: DateTime(2026, 11, 23),
            stato: StatoCheckIn.seguito,
          ),
        ]),
      );
      final oggi = p.where((e) => e.quando.day == 23).toList();
      expect(oggi.map((e) => e.quando.hour), [13]);
      // Il pasto segnato oggi torna domani.
      expect(p.where((e) => e.quando.day == 24), hasLength(4));
    });

    test('preferenze: interruttore generale e per pasto (RF_GN_2)', () {
      expect(
        promemoriaPasti(
          piano: _piano(),
          preferenze: const PreferenzeNotifiche(promemoriaPasti: false),
          adesso: _lunedi7,
        ),
        isEmpty,
      );
      final senzaColazione = promemoriaPasti(
        piano: _piano(),
        preferenze: const PreferenzeNotifiche(
          pastiDisattivati: {TipoPasto.colazione},
        ),
        adesso: _lunedi7,
      );
      expect(senzaColazione.any((e) => e.quando.hour == 8), isFalse);
      expect(senzaColazione, hasLength(30 - 7));
    });

    test('senza piano o prima dell\'inizio del piano: niente', () {
      expect(
        promemoriaPasti(
          piano: null,
          preferenze: const PreferenzeNotifiche(),
          adesso: _lunedi7,
        ),
        isEmpty,
      );
      final p = promemoriaPasti(
        piano: _piano(inizio: DateTime(2026, 11, 26)),
        preferenze: const PreferenzeNotifiche(),
        adesso: _lunedi7,
      );
      expect(p.first.quando, DateTime(2026, 11, 26, 8));
    });

    test('testo generico: nessun dato sanitario (RNF_S)', () {
      // DietaFinta parte da "oggi - 7 giorni" (data reale): la si ancora alla
      // data fissa del test, altrimenti dopo fine novembre 2026 il piano
      // "inizierebbe" dopo _lunedi7 e non ci sarebbero promemoria.
      final piano = DietaFinta.piano().copyWith(
        dataInizio: DateTime(2026, 11, 16),
      );
      final p = promemoriaPasti(
        piano: piano,
        preferenze: const PreferenzeNotifiche(),
        adesso: _lunedi7,
      );
      expect(p, isNotEmpty);
      final alimenti = {
        for (final g in piano.giorni)
          for (final pasto in g.pasti)
            for (final v in pasto.voci) v.alimento.nome.toLowerCase(),
      };
      for (final n in p) {
        expect(n.titolo, titoloNotifica);
        expect(n.testo, startsWith('È ora del check-in'));
        expect(n.testo, isNot(matches(RegExp(r'\d+\s*(g|kcal|kg)'))));
        for (final a in alimenti) {
          expect(n.testo.toLowerCase(), isNot(contains(a)));
        }
      }
    });
  });

  group('Promemoria della visita (RF_GN_4)', () {
    test('24 ore prima, con l\'ora e senza altro', () {
      final v = promemoriaVisita(
        // 15:30 a Roma (14:30 UTC): il testo usa sempre l'ora di Roma.
        inizioVisita: DateTime.utc(2026, 11, 25, 14, 30),
        preferenze: const PreferenzeNotifiche(),
        adesso: _lunedi7,
      )!;
      expect(v.quando, DateTime.utc(2026, 11, 24, 14, 30));
      expect(v.id, idPromemoriaVisita);
      expect(v.testo, contains('15:30'));
    });

    test('momento già passato, nessuna visita o promemoria spento: niente', () {
      expect(
        promemoriaVisita(
          inizioVisita: DateTime(2026, 11, 23, 18),
          preferenze: const PreferenzeNotifiche(),
          adesso: _lunedi7,
        ),
        isNull,
      );
      expect(
        promemoriaVisita(
          inizioVisita: null,
          preferenze: const PreferenzeNotifiche(),
          adesso: _lunedi7,
        ),
        isNull,
      );
      expect(
        promemoriaVisita(
          inizioVisita: DateTime(2026, 11, 26, 18),
          preferenze: const PreferenzeNotifiche(promemoriaVisite: false),
          adesso: _lunedi7,
        ),
        isNull,
      );
    });
  });

  group('Soglia "senza check-in" (RF_GN_3)', () {
    test('giorni interi, anche a cavallo del cambio d\'ora', () {
      expect(
        giorniSenzaCheckIn(DateTime(2026, 11, 20), DateTime(2026, 11, 23)),
        3,
      );
      expect(
        giorniSenzaCheckIn(
          DateTime(2026, 11, 23, 23),
          DateTime(2026, 11, 23, 1),
        ),
        0,
      );
      expect(
        giorniSenzaCheckIn(DateTime(2026, 10, 24), DateTime(2026, 10, 26)),
        2,
      );
    });

    test('avviso da $giorniSenzaCheckInAvviso giorni in su', () {
      final oggi = DateTime(2026, 11, 23);
      expect(giorniSenzaCheckInAvviso, 3);
      expect(daAvvisareInattivita(DateTime(2026, 11, 21), oggi), isFalse);
      expect(daAvvisareInattivita(DateTime(2026, 11, 20), oggi), isTrue);
      expect(daAvvisareInattivita(DateTime(2026, 11, 1), oggi), isTrue);
      expect(daAvvisareInattivita(null, oggi), isFalse);
      expect(
        daAvvisareInattivita(DateTime(2026, 11, 21), oggi, soglia: 2),
        isTrue,
      );
    });
  });

  group('Repository e aggiornamento (finti)', () {
    test(
      'commento e nuovo piano creano la notifica del paziente (RF_GN_6)',
      () async {
        final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
        await DietaFinta.carica(finte);
        var elenco = await finte.notifiche.elenco();
        expect(elenco.single.tipo, TipoNotifica.nuovoPiano);
        final ci = await finte.checkIn.registra(
          DietaFinta.pazienteId,
          CheckIn(
            pastoId: DietaFinta.piano().giorno(1)!.pasti.first.chiave,
            data: DateTime.now(),
            stato: StatoCheckIn.seguito,
          ),
        );
        await finte.commenti.crea(ci.id!, 'Bravo!');
        elenco = await finte.notifiche.elenco();
        expect(elenco.first.tipo, TipoNotifica.commento);
        expect(elenco.first.titolo, isNot(contains('Bravo')));
        expect(await finte.notifiche.nonLette(), 2);
        await finte.notifiche.segnaLetta(elenco.first.id);
        expect(await finte.notifiche.nonLette(), 1);
        await finte.notifiche.segnaTutteLette();
        expect(await finte.notifiche.nonLette(), 0);
      },
    );

    test('inattività: un avviso per periodo, solo pazienti attivi', () async {
      final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      final oggi = DateTime(2026, 11, 23);
      finte.notifiche.adesso = () => oggi;
      CheckIn c(int giorniFa) => CheckIn(
        pastoId: 'x',
        data: oggi.subtract(Duration(days: giorniFa)),
        stato: StatoCheckIn.seguito,
      );
      finte.checkIn.precarica('p1', [c(4)]); // Marco: fermo da 4 giorni
      finte.checkIn.precarica('p2', [c(1)]); // Sara: ieri
      finte.checkIn.precarica('p4', [c(9)]); // Luca: archiviato
      expect(await finte.notifiche.aggiornaAvvisiInattivita(), 1);
      final n = (await finte.notifiche.elenco()).single;
      expect(n.tipo, TipoNotifica.inattivita);
      expect(n.riferimento['paziente_id'], 'p1');
      expect(n.titolo, isNot(contains('Marco')));
      expect(await finte.notifiche.aggiornaAvvisiInattivita(), 0);
      // Torna e poi si ferma di nuovo: nuovo avviso.
      finte.checkIn.precarica('p1', [c(3)]);
      expect(await finte.notifiche.aggiornaAvvisiInattivita(), 1);
    });

    test('aggiornamento del paziente: programma, rispetta preferenze, consegna una volta', () async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      await DietaFinta.carica(finte);
      final adesso = DateTime.now();
      finte.notifiche.visite[DietaFinta.pazienteId] = adesso.add(
        const Duration(days: 3),
      );
      final agg = AggiornaNotifiche(finte.dip);
      await agg.paziente();
      final locali = finte.promemoria;
      final pasti = locali.programmati.keys.where((id) => id < 2000);
      expect(pasti, isNotEmpty);
      expect(locali.programmati[idPromemoriaVisita], isNotNull);
      // L'avviso "nuovo piano" della tabella è mostrato sul telefono una volta.
      expect(locali.mostrate.single.testo, contains('aggiornato il piano'));
      await agg.paziente();
      expect(locali.mostrate, hasLength(1));

      await finte.notifiche.salvaPreferenze(
        const PreferenzeNotifiche(
          promemoriaPasti: false,
          promemoriaVisite: false,
        ),
      );
      await agg.paziente();
      expect(locali.programmati, isEmpty);
    });

    test(
      'permesso negato: si programma, ma gli avvisi aspettano il permesso',
      () async {
        final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
        await DietaFinta.carica(finte);
        finte.promemoria.stato = PermessoNotifiche.negato;
        final agg = AggiornaNotifiche(finte.dip);
        await agg.paziente();
        expect(finte.promemoria.programmati, isNotEmpty);
        // "Nuovo piano" non è segnato come consegnato senza permesso...
        expect(finte.promemoria.mostrate, isEmpty);
        expect(await finte.notifiche.daConsegnare(), hasLength(1));
        // ...e arriva appena il permesso c'è.
        finte.promemoria.stato = PermessoNotifiche.concesso;
        await agg.paziente();
        expect(finte.promemoria.mostrate.single.testo, contains('piano'));
        expect(await finte.notifiche.daConsegnare(), isEmpty);
      },
    );

    test(
      'dati finti del nutrizionista: avviso di inattività per Paolo',
      () async {
        final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
        await DashboardFinta.carica(finte);
        await AggiornaNotifiche(finte.dip).nutrizionista();
        final avvisi = await finte.notifiche.elenco();
        expect(avvisi.map((n) => n.riferimento['paziente_id']), ['p3']);
        expect(finte.promemoria.mostrate, hasLength(1));
      },
    );

    test('senza rete: nessuna eccezione', () async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      await DietaFinta.carica(finte);
      finte.notifiche.nonRaggiungibile = true;
      await AggiornaNotifiche(finte.dip).paziente();
      expect(finte.promemoria.programmati, isEmpty);
    });
  });

  group('Schermate', () {
    void schermo(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
    }

    Future<void> apri(WidgetTester tester, Widget pagina) async {
      schermo(tester);
      await tester.pumpWidget(MaterialApp(theme: temaCenato(), home: pagina));
      await tester.pumpAndSettle();
    }

    testWidgets('elenco: non lette evidenziate, tocco = letta', (tester) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      finte.notifiche
        ..aggiungi(Ruolo.paziente, TipoNotifica.nuovoPiano, 'Piano aggiornato')
        ..aggiungi(
          Ruolo.paziente,
          TipoNotifica.visitaFissata,
          'Visita fissata',
        );
      await apri(tester, NotifichePage(repository: finte.notifiche));
      expect(find.text('Piano aggiornato'), findsOneWidget);
      expect(find.byKey(const Key('notifica-non-letta')), findsNWidgets(2));
      await tester.tap(find.text('Visita fissata'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifica-non-letta')), findsOneWidget);
      expect(await finte.notifiche.nonLette(), 1);
      await tester.tap(find.byKey(const Key('tutte-lette')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifica-non-letta')), findsNothing);
      expect(find.byKey(const Key('tutte-lette')), findsNothing);
    });

    testWidgets('elenco vuoto ed errore con Riprova', (tester) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      finte.notifiche.nonRaggiungibile = true;
      await apri(tester, NotifichePage(repository: finte.notifiche));
      expect(find.byType(ErroreView), findsOneWidget);
      finte.notifiche.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.text(TestiNotifiche.vuotoMessaggio), findsOneWidget);
    });

    testWidgets(
      'nutrizionista: all\'apertura calcola gli avvisi di inattività',
      (tester) async {
        final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
        final oggi = DateTime.now();
        finte.notifiche.adesso = () => oggi;
        finte.checkIn.precarica('p1', [
          CheckIn(
            pastoId: 'x',
            data: oggi.subtract(const Duration(days: 5)),
            stato: StatoCheckIn.seguito,
          ),
        ]);
        await apri(
          tester,
          NotifichePage(repository: finte.notifiche, perNutrizionista: true),
        );
        expect(
          find.textContaining('non fa check-in da $giorniSenzaCheckInAvviso'),
          findsOneWidget,
        );
      },
    );

    testWidgets('promemoria: interruttori salvati (UC_GN_2)', (tester) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      await apri(tester, PromemoriaPage(dip: finte.dip));
      expect(find.byKey(const Key('permesso-negato')), findsNothing);
      expect(find.text('alle 13:00'), findsOneWidget);
      await tester.tap(find.byKey(const Key('promemoria-colazione')));
      await tester.pumpAndSettle();
      var p = await finte.notifiche.preferenze();
      expect(p.pastoAttivo(TipoPasto.colazione), isFalse);
      expect(p.pastoAttivo(TipoPasto.cena), isTrue);
      await tester.tap(find.byKey(const Key('promemoria-pasti')));
      await tester.pumpAndSettle();
      p = await finte.notifiche.preferenze();
      expect(p.promemoriaPasti, isFalse);
      // Spento il generale, quelli per pasto non si toccano.
      final cena = tester.widget<SwitchListTile>(
        find.byKey(const Key('promemoria-cena')),
      );
      expect(cena.onChanged, isNull);
      await tester.tap(find.byKey(const Key('notifica-prova')));
      await tester.pumpAndSettle();
      expect(
        finte.promemoria.mostrate.single.testo,
        TestiPromemoria.testoProva,
      );
    });

    testWidgets('permesso negato: spiegazione, app usabile, impostazioni', (
      tester,
    ) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      finte.promemoria
        ..stato = PermessoNotifiche.negato
        ..rispostaRichiesta = PermessoNotifiche.negato;
      await apri(tester, PromemoriaPage(dip: finte.dip));
      expect(find.byKey(const Key('permesso-negato')), findsOneWidget);
      expect(
        find.textContaining('Impostazioni > App > Cenato'),
        findsOneWidget,
      );
      // Le preferenze si salvano lo stesso.
      await tester.tap(find.byKey(const Key('promemoria-cena')));
      await tester.pumpAndSettle();
      expect(
        (await finte.notifiche.preferenze()).pastoAttivo(TipoPasto.cena),
        isFalse,
      );
      await tester.tap(find.byKey(const Key('consenti-notifiche')));
      await tester.pumpAndSettle();
      expect(finte.promemoria.richiestePermesso, greaterThan(0));
      expect(finte.promemoria.impostazioniAperte, 1);
      // Concesso dalle impostazioni: al ritorno la spiegazione sparisce.
      finte.promemoria.stato = PermessoNotifiche.concesso;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('permesso-negato')), findsNothing);
    });
  });
}
