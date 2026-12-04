import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/check_in_finti.dart';
import 'package:cenato/data/finto/dieta_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:go_router/go_router.dart';

import 'package:cenato/core/router/rotte.dart';
import 'package:cenato/main.dart';
import 'package:cenato/presentation/comuni/commento_view.dart';
import 'package:cenato/presentation/comuni/stati_view.dart';
import 'package:cenato/presentation/paziente/andamento_page.dart';
import 'package:cenato/presentation/paziente/commenti_page.dart';
import 'package:cenato/presentation/paziente/paziente_shell.dart';
import 'package:cenato/presentation/paziente/storico_page.dart';

/// Scheda "[MC] Lettura dei commenti (paziente)": UC_GC_2, RF_GC_2, RF_GM_4,
/// RF_GD_8, NP_1_PAZ. Solo repository finti (i dati di prova hanno 3
/// commenti del nutrizionista, tutti nuovi).

DateTime _adesso() => DateTime(2026, 11, 23, 12);

const _paz = DietaFinta.pazienteId;

Future<DipendenzeFinte> _dipendenze({
  bool conDati = true,
  DateTime Function() adesso = _adesso,
}) async {
  final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
  finte.checkIn.adesso = adesso;
  await DietaFinta.carica(finte);
  if (conDati) await CheckInFinti.carica(finte, oggi: adesso());
  return finte;
}

void _schermoAlto(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 8000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
}

Future<void> _apriCommenti(WidgetTester tester, DipendenzeFinte finte) async {
  _schermoAlto(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: temaCenato(),
      home: CommentiPage(dip: finte.dip),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Repository: elenco, non letti, segna letti', () {
    test(
      'tutti i commenti dal più recente, con riferimento al pasto',
      () async {
        final finte = await _dipendenze();
        final tutti = await finte.checkIn.ultimiCommenti(_paz, limite: null);
        expect(tutti, hasLength(3));
        for (var i = 1; i < tutti.length; i++) {
          expect(
            tutti[i - 1].creatoIl.isAfter(tutti[i].creatoIl),
            isTrue,
            reason: 'più recenti in alto',
          );
        }
        expect(tutti.every((m) => m.nonLetto && m.id != null), isTrue);
        expect(tutti.every((m) => m.tipo != null), isTrue);
        // L'Andamento ne mostra ancora solo 3 al massimo.
        expect(await finte.checkIn.ultimiCommenti(_paz), hasLength(3));
      },
    );

    test('segna letti: azzera i non letti e avvisa una volta', () async {
      final finte = await _dipendenze();
      var avvisi = 0;
      finte.commenti.addListener(() => avvisi++);
      expect(await finte.commenti.nonLetti(_paz), 3);
      expect(await finte.commenti.segnaLetti(_paz), 3);
      expect(await finte.commenti.nonLetti(_paz), 0);
      expect(await finte.commenti.segnaLetti(_paz), 0);
      expect(avvisi, 1);
      final tutti = await finte.checkIn.ultimiCommenti(_paz, limite: null);
      expect(tutti.every((m) => m.lettoIl == _adesso()), isTrue);
      // Lo storico vede lo stesso stato di lettura.
      final pagina = await finte.checkIn.storico(_paz, al: _adesso());
      final commenti = [
        for (final g in pagina.giorni)
          for (final v in g.voci) ...v.commenti,
      ];
      expect(commenti, isNotEmpty);
      expect(commenti.every((m) => !m.nonLetto), isTrue);
    });

    test('un nuovo commento torna a contare come non letto', () async {
      final finte = await _dipendenze();
      await finte.commenti.segnaLetti(_paz);
      final ci = finte.checkIn.righeDi(_paz).first;
      await finte.commenti.crea(ci.id!, 'Bravo!');
      expect(await finte.commenti.nonLetti(_paz), 1);
    });
  });

  group('Schermata Commenti (UC_GC_2)', () {
    testWidgets('elenco con giorno e pasto; i nuovi evidenziati, poi letti', (
      tester,
    ) async {
      final finte = await _dipendenze();
      await _apriCommenti(tester, finte);
      expect(find.byType(CommentoView), findsNWidgets(3));
      expect(find.byKey(const Key('commento-nuovo')), findsNWidgets(3));
      expect(
        find.textContaining('Nessun problema per la pizza', findRichText: true),
        findsOneWidget,
      );
      // Riferimento al check-in: "lun 16 nov · Cena" o simile.
      expect(find.textContaining(' · '), findsNWidgets(3));
      // Apertura = letti (il badge si azzera), ma in questa apertura restano
      // evidenziati.
      expect(await finte.commenti.nonLetti(_paz), 0);
      expect(find.byKey(const Key('commento-nuovo')), findsNWidgets(3));

      // Riaprendo non sono più nuovi.
      await tester.pumpWidget(const SizedBox());
      await _apriCommenti(tester, finte);
      expect(find.byType(CommentoView), findsNWidgets(3));
      expect(find.byKey(const Key('commento-nuovo')), findsNothing);
    });

    testWidgets('sola lettura: nessun campo, nessun pulsante di modifica', (
      tester,
    ) async {
      await _apriCommenti(tester, await _dipendenze());
      expect(find.byType(TextField), findsNothing);
      expect(find.byIcon(Icons.edit), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.byIcon(Icons.reply), findsNothing);
    });

    testWidgets('senza commenti: stato vuoto con messaggio', (tester) async {
      await _apriCommenti(tester, await _dipendenze(conDati: false));
      expect(find.byType(StatoVuotoView), findsOneWidget);
      expect(find.text(TestiCommenti.vuotoMessaggio), findsOneWidget);
    });

    testWidgets('errore di rete: Riprova, poi l\'elenco', (tester) async {
      final finte = await _dipendenze();
      finte.collegamento.nonRaggiungibile = true;
      await _apriCommenti(tester, finte);
      expect(find.byType(ErroreView), findsOneWidget);
      finte.collegamento.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byType(CommentoView), findsNWidgets(3));
    });

    testWidgets('pull-to-refresh ricarica l\'elenco', (tester) async {
      final finte = await _dipendenze();
      await _apriCommenti(tester, finte);
      final ci = finte.checkIn.righeDi(_paz).first;
      await finte.commenti.crea(ci.id!, 'Commento arrivato dopo');
      // Pull-to-refresh (lo stesso callback del gesto).
      tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
      await tester.pumpAndSettle();
      expect(find.byType(CommentoView), findsNWidgets(4));
      expect(find.byKey(const Key('commento-nuovo')), findsOneWidget);
    });
  });

  group('Storico e badge', () {
    testWidgets('storico del paziente: commento accanto al check-in, nuovo', (
      tester,
    ) async {
      _schermoAlto(tester);
      final finte = await _dipendenze();
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: StoricoPage(dip: finte.dip, adesso: _adesso),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('commento-storico')), findsWidgets);
      expect(find.byKey(const Key('commento-nuovo')), findsWidgets);
    });

    testWidgets('storico del nutrizionista: niente "Nuovo"', (tester) async {
      _schermoAlto(tester);
      final finte = await _dipendenze();
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: StoricoPage(dip: finte.dip, adesso: _adesso, pazienteId: _paz),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('commento-storico')), findsWidgets);
      expect(find.byKey(const Key('commento-nuovo')), findsNothing);
    });

    testWidgets('badge su Andamento; dopo la schermata Commenti si azzera', (
      tester,
    ) async {
      _schermoAlto(tester);
      final finte = await _dipendenze(adesso: DateTime.now);
      await tester.pumpWidget(CenatoApp(dip: finte.dip));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('badge-commenti')), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(const Key('badge-commenti')).first,
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      // Si apre la schermata Commenti (dalla voce in Andamento).
      GoRouter.of(tester.element(find.byType(PazienteShell)))
          .push(Rotte.pazienteCommenti);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('commento-nuovo')), findsNWidgets(3));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('badge-commenti')), findsNothing);
    });

    testWidgets('Andamento: ultimi commenti evidenziati e voce Commenti', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final finte = await _dipendenze();
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: AndamentoPage(dip: finte.dip, adesso: _adesso),
        ),
      );
      await tester.pumpAndSettle();
      // Card "Ultimi commenti" con lo stesso widget, evidenziati.
      expect(find.byKey(const Key('commento-andamento')), findsNWidgets(3));
      expect(find.byKey(const Key('commento-nuovo')), findsNWidgets(3));
      expect(find.text('3 nuovi'), findsOneWidget);
      await finte.commenti.segnaLetti(_paz);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('commento-nuovo')), findsNothing);
      expect(find.text('Tutti i commenti del nutrizionista'), findsOneWidget);
    });
  });
}
