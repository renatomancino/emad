import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/check_in_finti.dart';
import 'package:cenato/data/finto/dieta_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/regole/aderenza.dart';
import 'package:cenato/domain/repository/check_in_repository.dart';
import 'package:cenato/presentation/paziente/storico_page.dart';

/// Scheda "[MC] Storico dei check-in (paziente)": UC_GD_3, RF_GD_8,
/// NP_1_PAZ. Solo repository finti, con 35 giorni di dati di prova.

/// Lunedì 23/11/2026: "oggi" fisso dei test.
DateTime _adesso() => DateTime(2026, 11, 23, 12);

void main() {
  Future<DipendenzeFinte> dipendenze({bool conDati = true}) async {
    final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
    finte.checkIn.adesso = _adesso;
    await DietaFinta.carica(finte);
    if (conDati) await CheckInFinti.carica(finte, oggi: _adesso());
    return finte;
  }

  group('Repository finto: pagine di 14 giorni', () {
    test('35 giorni di dati in 3 pagine, dal più recente', () async {
      final finte = await dipendenze();
      final r = finte.checkIn;
      expect(CheckInRepository.giorniPerPagina, 14);
      final p1 = await r.storico(DietaFinta.pazienteId, al: _adesso());
      // Oggi non ha check-in: la prima pagina va da ieri a 13 giorni fa.
      expect(p1.giorni, hasLength(13));
      expect(p1.giorni.first.data, DateTime(2026, 11, 22));
      expect(p1.altri, isTrue);
      final p2 = await r.storico(
        DietaFinta.pazienteId,
        al: p1.dal.subtract(const Duration(days: 1)),
      );
      expect(p2.giorni, hasLength(14));
      final p3 = await r.storico(
        DietaFinta.pazienteId,
        al: p2.dal.subtract(const Duration(days: 1)),
      );
      expect(p3.giorni, hasLength(CheckInFinti.giorni - 27));
      expect(p3.altri, isFalse);
      // Nessun giorno ripetuto tra le pagine.
      final date = [
        ...p1.giorni,
        ...p2.giorni,
        ...p3.giorni,
      ].map((g) => g.data);
      expect(date.toSet(), hasLength(date.length));
    });

    test('aderenza del giorno con la funzione unica; extra a parte', () async {
      final finte = await dipendenze();
      final p1 = await finte.checkIn.storico(
        DietaFinta.pazienteId,
        al: _adesso(),
      );
      // Ieri: 2 pasti segnati su 4.
      final ieri = p1.giorni.first;
      expect(ieri.pastiPrevisti, hasLength(4));
      expect(ieri.voci, hasLength(2));
      expect(
        ieri.aderenza,
        aderenzaGiorno(ieri.pastiPrevisti, ieri.voci.map((v) => v.checkIn)),
      );
      // Due giorni fa c'è un pasto extra (dati di prova), senza punteggio.
      final dueGiorniFa = p1.giorni.firstWhere(
        (g) => g.data == DateTime(2026, 11, 21),
      );
      expect(dueGiorniFa.extra, hasLength(1));
      expect(dueGiorniFa.extra.single.etichetta, 'Dolce');
    });

    test('commenti del nutrizionista e alternativa scelta', () async {
      final finte = await dipendenze();
      final tutte = <dynamic>[];
      DateTime al = _adesso();
      while (true) {
        final p = await finte.checkIn.storico(DietaFinta.pazienteId, al: al);
        tutte.addAll(p.giorni.expand((g) => g.voci));
        if (!p.altri) break;
        al = p.dal.subtract(const Duration(days: 1));
      }
      final conCommento = tutte.where((v) => v.commenti.isNotEmpty).toList();
      expect(conCommento, hasLength(3));
      final alternativa = tutte.firstWhere(
        (v) => v.checkIn.stato == StatoCheckIn.alternativa,
      );
      expect(alternativa.alternativaNome, isNotNull);
      expect(alternativa.alternativaQuantitaG, isNotNull);
    });
  });

  group('Schermata Storico', () {
    Future<void> apri(WidgetTester tester, DipendenzeFinte finte) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: StoricoPage(dip: finte.dip, adesso: _adesso),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('stato vuoto senza check-in (UC_GD_3, 2.1)', (tester) async {
      await apri(tester, await dipendenze(conDati: false));
      expect(find.byKey(const Key('storico-vuoto')), findsOneWidget);
      expect(find.text(TestiStorico.vuotoMessaggio), findsOneWidget);
    });

    testWidgets('giorni con stato, aderenza e commenti; sola lettura', (
      tester,
    ) async {
      await apri(tester, await dipendenze());
      expect(find.text('Domenica 22 novembre'), findsOneWidget);
      expect(find.text('2 di 4 pasti segnati'), findsOneWidget);
      expect(find.textContaining('Aderenza'), findsWidgets);
      // Nessun controllo per modificare: niente pulsanti di stato o campi.
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('scorrendo carica tutte le pagine fino all\'inizio', (
      tester,
    ) async {
      await apri(tester, await dipendenze());
      await tester.scrollUntilVisible(
        find.byKey(const Key('storico-fine')),
        800,
        scrollable: find.descendant(
          of: find.byKey(const Key('storico-elenco')),
          matching: find.byType(Scrollable),
        ),
        maxScrolls: 200,
      );
      await tester.pumpAndSettle();
      expect(find.text(TestiStorico.fine), findsOneWidget);
    });

    testWidgets('commento del nutrizionista in evidenza', (tester) async {
      await apri(tester, await dipendenze());
      await tester.scrollUntilVisible(
        find.byKey(const Key('commento-storico')).first,
        400,
        scrollable: find.descendant(
          of: find.byKey(const Key('storico-elenco')),
          matching: find.byType(Scrollable),
        ),
        maxScrolls: 200,
      );
      expect(find.textContaining('Il tuo nutrizionista'), findsWidgets);
    });

    testWidgets('errore di caricamento: Riprova', (tester) async {
      final finte = await dipendenze();
      finte.checkIn.nonRaggiungibile = true;
      await apri(tester, finte);
      expect(find.text('Riprova'), findsOneWidget);
      finte.checkIn.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.text('Domenica 22 novembre'), findsOneWidget);
    });

    testWidgets('tira per aggiornare senza rete: restano i giorni già visti', (
      tester,
    ) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      finte.checkIn.nonRaggiungibile = true;
      await tester.fling(
        find.byKey(const Key('storico-elenco')),
        const Offset(0, 600),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('Domenica 22 novembre'), findsOneWidget);
      expect(find.text(TestiStorico.aggiornamentoFallito), findsOneWidget);
    });
  });
}
