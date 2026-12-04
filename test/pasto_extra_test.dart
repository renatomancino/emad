import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/costanti/etichette_pasto.dart';
import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/dieta_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/pasto_extra.dart';
import 'package:cenato/domain/modelli/piano_alimentare.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/regole/aderenza.dart';
import 'package:cenato/domain/regole/check_in.dart';
import 'package:cenato/presentation/paziente/oggi_page.dart';
import 'package:cenato/presentation/paziente/pasto_extra_sheet.dart';

/// Scheda "[MC] Pasto extra e fuori piano rapido": UC_GD_2, RF_GD_6,
/// RF_GD_7, SC_GD_3, RNF_U_1. Solo repository finti.

/// Lunedì 23/11/2026 alle 16: "oggi" fisso (ora della merenda).
DateTime _adesso() => DateTime(2026, 11, 23, 16);

void main() {
  test('etichette rapide in un elenco unico', () {
    expect(EtichettePasto.tutte, [
      'Pizza',
      'Ristorante',
      'Dolce',
      'Aperitivo',
      'Altro',
    ]);
    for (final e in EtichettePasto.tutte) {
      expect(e.length, lessThanOrEqualTo(40)); // vincolo del database
    }
  });

  test('pasto extra: etichetta o nota, nota al massimo 140 caratteri', () {
    expect(validaPastoExtra(), isNotNull);
    expect(validaPastoExtra(nota: '   '), isNotNull);
    expect(validaPastoExtra(etichetta: 'Dolce'), isNull);
    expect(validaPastoExtra(nota: 'x' * 141), contains('140'));
  });

  test('tipo proposto secondo l\'ora', () {
    expect(tipoPerOrario(DateTime(2026, 1, 1, 8)), TipoPasto.colazione);
    expect(tipoPerOrario(DateTime(2026, 1, 1, 11)), TipoPasto.spuntino);
    expect(tipoPerOrario(DateTime(2026, 1, 1, 13)), TipoPasto.pranzo);
    expect(tipoPerOrario(DateTime(2026, 1, 1, 17)), TipoPasto.merenda);
    expect(tipoPerOrario(DateTime(2026, 1, 1, 21)), TipoPasto.cena);
  });

  test('il pasto extra non cambia l\'aderenza calcolata (RF_GD_6)', () async {
    final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
    finte.checkIn.adesso = _adesso;
    await DietaFinta.carica(finte);
    final pasti = (await finte.piani.corrente(DietaFinta.pazienteId))!
        .giorno(1)!
        .pasti;
    final ids = pasti.map((p) => p.chiave);
    await finte.checkIn.registra(
      DietaFinta.pazienteId,
      CheckIn(
        pastoId: pasti.first.chiave,
        data: _adesso(),
        stato: StatoCheckIn.seguito,
      ),
    );
    Future<double?> indice() async => aderenzaGiorno(
      ids,
      await finte.checkIn.delGiorno(DietaFinta.pazienteId, _adesso()),
    );
    final prima = await indice();
    expect(prima, 0.25);
    // Tre pasti extra lo stesso giorno: l'indice non si muove.
    for (final e in ['Dolce', 'Pizza', 'Aperitivo']) {
      await finte.checkIn.registraExtra(
        DietaFinta.pazienteId,
        PastoExtra(data: _adesso(), tipo: TipoPasto.merenda, etichetta: e),
      );
    }
    expect(await indice(), prima);
    expect(
      await finte.checkIn.extraDelGiorno(DietaFinta.pazienteId, _adesso()),
      hasLength(3),
    );
  });

  group('Sezione Oggi', () {
    void schermoAlto(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
    }

    Future<DipendenzeFinte> dipendenze() async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      finte.checkIn.adesso = _adesso;
      await DietaFinta.carica(finte);
      return finte;
    }

    Future<void> apri(WidgetTester tester, DipendenzeFinte finte) async {
      schermoAlto(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: OggiPage(dip: finte.dip, adesso: _adesso),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('pasto extra in 3 tocchi: apri, etichetta, Salva', (
      tester,
    ) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      await tester.tap(find.byKey(const Key('aggiungi-pasto-extra')));
      await tester.pumpAndSettle();
      // Alle 16 il tipo proposto è la merenda.
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('tipo-extra-merenda')))
            .selected,
        isTrue,
      );
      await tester.tap(find.byKey(const Key('etichetta-Dolce')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      final extra = finte.checkIn.extraDi(DietaFinta.pazienteId).single;
      expect(extra.tipo, TipoPasto.merenda);
      expect(extra.etichetta, 'Dolce');
      expect(find.text('Merenda · Dolce'), findsOneWidget);
      expect(find.text('Non contano nell\'aderenza.'), findsOneWidget);
      // Nessun check-in: il riepilogo dei pasti previsti non cambia.
      expect(find.text('0 di 4 pasti segnati'), findsOneWidget);
    });

    testWidgets('pasto extra con rete assente: foglio aperto, dati tenuti, '
        'Riprova', (tester) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      await tester.tap(find.byKey(const Key('aggiungi-pasto-extra')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('etichetta-Pizza')));
      await tester.enterText(find.byKey(const Key('nota-extra')), 'Con amici');
      finte.checkIn.nonRaggiungibile = true;
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('foglio-pasto-extra')), findsOneWidget);
      expect(find.textContaining('Pasto extra non salvato'), findsOneWidget);
      expect(find.text('Con amici'), findsOneWidget);
      finte.checkIn.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('foglio-pasto-extra')), findsNothing);
      final extra = finte.checkIn.extraDi(DietaFinta.pazienteId).single;
      expect(extra.etichetta, 'Pizza');
      expect(extra.nota, 'Con amici');
    });

    testWidgets('senza etichetta né nota "Salva" è disattivato', (
      tester,
    ) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      await tester.tap(find.byKey(const Key('aggiungi-pasto-extra')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Salva'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('SC_GD_3: Fuori piano con un\'etichetta in 3 tocchi', (
      tester,
    ) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      final pranzo = (await finte.piani.corrente(DietaFinta.pazienteId))!
          .giorno(1)!
          .pasti[2];
      await tester.tap(
        find.descendant(
          of: find.byKey(Key('pasto-${pranzo.chiave}')),
          matching: find.byKey(const Key('stato-fuori_piano')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('etichetta-Ristorante')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      final ci = (await finte.checkIn.delGiorno(
        DietaFinta.pazienteId,
        _adesso(),
      )).single;
      expect(ci.stato, StatoCheckIn.fuoriPiano);
      expect(ci.etichetta, 'Ristorante');
      expect(ci.nota, isNull);
      // L'etichetta non cambia i punti: Fuori piano vale sempre 0,5.
      expect(ci.stato.punti, 0.5);
      expect(find.text('Ristorante'), findsWidgets);
    });
  });
}
