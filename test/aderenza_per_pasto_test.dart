import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/data/finto/dashboard_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/pasto_extra.dart';
import 'package:cenato/domain/modelli/piano_alimentare.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/modelli/storico.dart';
import 'package:cenato/domain/regole/aderenza_per_pasto.dart';
import 'package:cenato/domain/regole/soglie.dart';
import 'package:cenato/main.dart';

/// Scheda "[RM] Aderenza per pasto" (UC_GM_3, SC_GM_3, RF_GM_5).
void main() {
  // Venerdì 4 dicembre 2026 e le settimane prima.
  final venerdi = DateTime(2026, 12, 4);

  GiornoStorico giorno(
    DateTime d,
    Map<TipoPasto, StatoCheckIn> stati, {
    bool extra = false,
  }) => GiornoStorico(
    data: d,
    pastiPrevisti: [for (final t in stati.keys) t.name],
    voci: [
      for (final e in stati.entries)
        VoceStorico(
          tipo: e.key,
          checkIn: CheckIn(pastoId: e.key.name, data: d, stato: e.value),
        ),
    ],
    extra: [
      if (extra) PastoExtra(data: d, etichetta: 'Dolce', tipo: TipoPasto.cena),
    ],
  );

  /// [n] venerdì consecutivi all'indietro con la cena nello stato [stato].
  List<GiornoStorico> venerdi_(int n, StatoCheckIn Function(int i) stato) => [
    for (var i = 0; i < n; i++)
      giorno(venerdi.subtract(Duration(days: 7 * i)), {
        TipoPasto.cena: stato(i),
        TipoPasto.pranzo: StatoCheckIn.seguito,
      }, extra: true),
  ];

  AderenzaPerPasto calcola(List<GiornoStorico> g) => aderenzaPerPasto(
    g,
    dal: venerdi.subtract(const Duration(days: 8 * 7)),
    al: venerdi,
  );

  test('soglia minima di default: $minimoCheckInPerCella', () {
    expect(minimoCheckInPerCella, 5);
  });

  test('sotto soglia: conteggi sì, percentuale no', () {
    final r = calcola(venerdi_(4, (_) => StatoCheckIn.seguito));
    final c = r.cella(TipoPasto.cena, DateTime.friday);
    expect(c.numero, 4);
    expect(c.media, 1);
    expect(c.percentuale, isNull);
    expect(r.insufficiente, isTrue);
    expect(r.puntiDeboli(), isEmpty);
  });

  test('tutti saltati: 0% e punto debole', () {
    final r = calcola(venerdi_(5, (_) => StatoCheckIn.saltato));
    final c = r.cella(TipoPasto.cena, DateTime.friday);
    expect(c.percentuale, 0);
    expect(c.conteggi[StatoCheckIn.saltato], 5);
    expect(r.puntiDeboli().single.nome, 'Cena del venerdì');
  });

  test('mix: stessa tabella punti, fuori piano a 0,5 e distinto', () {
    const stati = [
      StatoCheckIn.seguito,
      StatoCheckIn.alternativa,
      StatoCheckIn.fuoriPiano,
      StatoCheckIn.fuoriPiano,
      StatoCheckIn.saltato,
    ];
    final r = calcola(venerdi_(5, (i) => stati[i]));
    final c = r.cella(TipoPasto.cena, DateTime.friday);
    expect(c.percentuale, closeTo((1 + 1 + 0.5 + 0.5 + 0) / 5, 1e-9));
    expect(c.conteggi[StatoCheckIn.fuoriPiano], 2);
    expect(c.conteggi[StatoCheckIn.alternativa], 1);
    expect(r.puntiDeboli().single.media, closeTo(0.6, 1e-9));
    // Il pranzo è sempre seguito: non è un punto debole.
    expect(r.cella(TipoPasto.pranzo, DateTime.friday).percentuale, 1);
  });

  test('i pasti extra non entrano', () {
    final r = calcola(venerdi_(5, (_) => StatoCheckIn.seguito));
    // 5 cene + 5 pranzi; i 5 pasti extra (cena) non contano.
    expect(r.numero, 10);
    expect(r.cella(TipoPasto.cena, DateTime.friday).numero, 5);
  });

  test('fuori dal periodo non conta; totale per tipo', () {
    final g = venerdi_(10, (_) => StatoCheckIn.seguito);
    final r = aderenzaPerPasto(
      g,
      dal: venerdi.subtract(const Duration(days: 13)),
      al: venerdi,
    );
    expect(r.cella(TipoPasto.cena, DateTime.friday).numero, 2);
    expect(r.totale(TipoPasto.cena).numero, 2);
    expect(r.tipi, [TipoPasto.pranzo, TipoPasto.cena]);
  });

  test('ordine dei punti deboli e nomi', () {
    final g = <GiornoStorico>[
      for (var i = 0; i < 5; i++) ...[
        giorno(venerdi.subtract(Duration(days: 7 * i)), {
          TipoPasto.cena: StatoCheckIn.saltato,
        }),
        giorno(venerdi.subtract(Duration(days: 7 * i + 5)), {
          TipoPasto.colazione: i < 3
              ? StatoCheckIn.fuoriPiano
              : StatoCheckIn.seguito,
        }),
      ],
    ];
    final r = calcola(g);
    final deboli = r.puntiDeboli();
    expect(deboli.map((c) => c.nome), [
      'Cena del venerdì',
      'Colazione della domenica',
    ]);
    expect(deboli.last.media, closeTo(0.7, 1e-9));
  });

  group('sezione Per pasto nel dettaglio', () {
    Future<void> apri(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4800);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      await DashboardFinta.carica(finte);
      await tester.pumpWidget(CenatoApp(dip: finte.dip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marco'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('scheda-perPasto')));
      await tester.tap(find.byKey(const Key('scheda-perPasto')));
      await tester.pumpAndSettle();
    }

    testWidgets('4 settimane: dati insufficienti per casella', (tester) async {
      await apri(tester);
      expect(find.byKey(const Key('per-pasto-insufficienti')), findsOneWidget);
      // Ma il totale per tipo (28 giorni) ha la percentuale.
      expect(find.byKey(const Key('cella-cena-tutti')), findsOneWidget);
      expect(find.text('–'), findsWidgets);
    });

    testWidgets('8 settimane: griglia, punto debole e dettaglio', (
      tester,
    ) async {
      await apri(tester);
      await tester.tap(find.text('8 settimane'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('per-pasto-insufficienti')), findsNothing);
      expect(find.textContaining('Cena del venerdì: '), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('cella-cena-5')));
      await tester.tap(find.byKey(const Key('cella-cena-5')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('conteggio-fuoriPiano')), findsOneWidget);
      expect(find.byKey(const Key('conteggio-saltato')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Apri nel piano'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Salva e assegna'), findsOneWidget);
    });

    testWidgets('360 dp: scorrendo fino a Domenica i nomi dei pasti restano', (
      tester,
    ) async {
      await apri(tester);
      // Telefono stretto: 360 dp di larghezza.
      tester.view.physicalSize = const Size(900, 4800);
      await tester.pumpAndSettle();
      await tester.tap(find.text('8 settimane'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('griglia-per-pasto')),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      final larghezza =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      // Colonna "Tutti" della cena e nome "Cena" entrambi dentro lo schermo.
      final tutti = tester.getRect(find.byKey(const Key('cella-cena-tutti')));
      expect(tutti.right, lessThanOrEqualTo(larghezza));
      final cena = tester.getRect(find.text('Cena').last);
      expect(cena.left, greaterThanOrEqualTo(0));
      expect(cena.right, lessThan(tutti.left));
    });
  });
}
