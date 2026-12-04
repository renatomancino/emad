import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/check_in_finti.dart';
import 'package:cenato/data/finto/dieta_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/data/finto/misure_repository_finto.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/misura_peso.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/modelli/storico.dart';
import 'package:cenato/domain/regole/aderenza.dart';
import 'package:cenato/domain/regole/andamento.dart';
import 'package:cenato/domain/repository/pazienti_repository.dart'
    show ErroreOperazione;
import 'package:cenato/presentation/comuni/grafici_andamento.dart';
import 'package:cenato/presentation/paziente/andamento_page.dart';

/// Scheda "[MC] Peso, grafici e sezione Andamento": UC_GM_1, UC_GM_2,
/// SC_GM_1, SC_GM_2, RF_GM_1, RF_GM_2, RF_GM_4. Solo repository finti.

/// Lunedì 23/11/2026: "oggi" fisso dei test.
DateTime _adesso() => DateTime(2026, 11, 23, 12);

MisuraPeso _p(int giorno, double kg) =>
    MisuraPeso(data: DateTime(2026, 11, giorno), valoreKg: kg);

/// Un giorno dello storico con [punti] (uno per pasto segnato) su [previsti].
GiornoStorico _g(DateTime d, List<StatoCheckIn> stati, {int previsti = 4}) =>
    GiornoStorico(
      data: d,
      pastiPrevisti: [for (var i = 0; i < previsti; i++) 'p$i'],
      voci: [
        for (var i = 0; i < stati.length; i++)
          VoceStorico(
            checkIn: CheckIn(pastoId: 'p$i', data: d, stato: stati[i]),
            tipo: DietaFinta.piano().giorno(1)!.pasti[i].tipo,
          ),
      ],
    );

void main() {
  group('Peso (RF_GM_1)', () {
    test('validazione: 20-300 kg, virgola, un decimale', () {
      expect(validaPeso('72,5'), isNull);
      expect(leggiPeso('72,5'), 72.5);
      expect(validaPeso(''), isNotNull);
      expect(validaPeso('abc'), isNotNull);
      expect(validaPeso('19.9'), contains('20'));
      expect(validaPeso('300.1'), contains('300'));
      expect(validaPeso('72,55'), contains('decimale'));
    });

    test('variazione dalla prima misura, in qualunque ordine', () {
      expect(variazionePeso(const []), isNull);
      final una = variazionePeso([_p(10, 74)])!;
      expect(una.sola, isTrue);
      expect(una.differenzaKg, 0);
      final v = variazionePeso([_p(20, 72.4), _p(1, 74), _p(10, 73.1)])!;
      expect(v.attuale.valoreKg, 72.4);
      expect(v.iniziale.valoreKg, 74);
      expect(v.differenzaKg, -1.6);
      expect(v.sola, isFalse);
    });

    test('una misura al giorno: la seconda solo con conferma', () async {
      final r = MisureRepositoryFinto(adesso: _adesso);
      await r.registraPeso('p1', data: _adesso(), valoreKg: 74);
      await expectLater(
        r.registraPeso('p1', data: _adesso(), valoreKg: 73.5),
        throwsA(
          isA<ErroreOperazione>().having(
            (e) => e.codice,
            'codice',
            'peso_esistente',
          ),
        ),
      );
      await r.registraPeso(
        'p1',
        data: _adesso(),
        valoreKg: 73.5,
        sostituisci: true,
      );
      final pesi = await r.pesi('p1');
      expect(pesi, hasLength(1));
      expect(pesi.single.valoreKg, 73.5);
    });

    test('il peso inserito da un altro non si sostituisce', () async {
      final r = MisureRepositoryFinto(adesso: _adesso)..utenteId = 'nut';
      await r.registraPeso('p1', data: _adesso(), valoreKg: 74);
      r.utenteId = 'paz';
      expect(
        () => r.registraPeso(
          'p1',
          data: _adesso(),
          valoreKg: 73,
          sostituisci: true,
        ),
        throwsA(
          isA<ErroreOperazione>().having((e) => e.codice, 'c', 'peso_altrui'),
        ),
      );
    });

    test('niente pesi nel futuro', () async {
      final r = MisureRepositoryFinto(adesso: _adesso);
      expect(
        () => r.registraPeso('p1', data: DateTime(2026, 11, 24), valoreKg: 74),
        throwsA(isA<ErroreOperazione>()),
      );
    });
  });

  group('Aderenza nel tempo (RF_GM_2, RF_GM_4)', () {
    test('giorni senza check-in valgono 0, prima del piano niente', () {
      final indici = indiciGiornalieri(
        giorni: [
          _g(DateTime(2026, 11, 20), [
            StatoCheckIn.seguito,
            StatoCheckIn.seguito,
          ]),
        ],
        dal: DateTime(2026, 11, 17),
        al: DateTime(2026, 11, 21),
        inizioPiano: DateTime(2026, 11, 19),
        pastiPrevisti: (_) => ['a', 'b', 'c', 'd'],
      );
      expect(indici[DateTime(2026, 11, 17)], isNull);
      expect(indici[DateTime(2026, 11, 18)], isNull);
      expect(indici[DateTime(2026, 11, 19)], 0);
      expect(indici[DateTime(2026, 11, 20)], 0.5);
      expect(indici[DateTime(2026, 11, 21)], 0);
    });

    test('confronto tra le due settimane fino a ieri con mediaAderenza', () {
      // Ultima settimana (16-22/11) tutta a 1; precedente (9-15/11) a 0,5.
      final indici = <DateTime, double?>{
        for (var d = 9; d <= 22; d++) DateTime(2026, 11, d): d >= 16 ? 1 : 0.5,
        // Oggi non conta, anche se basso.
        DateTime(2026, 11, 23): 0,
      };
      final c = confrontoSettimane(indici, _adesso());
      expect(c.ultima, 1);
      expect(c.precedente, 0.5);
      expect(c.differenzaPunti, 50);
      expect(c.tendenza, Tendenza.meglio);
      // Stessa formula del resto dell'app (nessuna seconda formula).
      expect(c.precedente, mediaAderenza([for (var d = 9; d <= 15; d++) 0.5]));
    });

    test('tendenza stabile entro 2 punti, peggio sotto', () {
      expect(
        const ConfrontoAderenza(ultima: 0.81, precedente: 0.8).tendenza,
        Tendenza.stabile,
      );
      expect(
        const ConfrontoAderenza(ultima: 0.5, precedente: 0.8).tendenza,
        Tendenza.peggio,
      );
      expect(
        const ConfrontoAderenza(ultima: 0.5, precedente: null).tendenza,
        isNull,
      );
    });

    test('medie settimanali dal più vecchio, blocchi di 7 giorni', () {
      final indici = <DateTime, double?>{
        for (var d = 1; d <= 14; d++) DateTime(2026, 11, d): d <= 7 ? 0.5 : 1,
      };
      final s = aderenzaSettimanale(
        indici,
        dal: DateTime(2026, 11, 1),
        al: DateTime(2026, 11, 14),
      );
      expect(s, hasLength(2));
      expect(s.first.inizio, DateTime(2026, 11, 1));
      expect(s.first.media, 0.5);
      expect(s.last.media, 1);
    });

    test('periodi dei grafici', () {
      expect(
        PeriodoGrafico.quattroSettimane.dal(_adesso()),
        DateTime(2026, 10, 27),
      );
      expect(
        PeriodoGrafico.tutto.dal(_adesso(), inizio: DateTime(2026, 9, 1)),
        DateTime(2026, 9, 1),
      );
    });
  });

  group('Schermata Andamento', () {
    void schermoAlto(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
    }

    Future<DipendenzeFinte> dipendenze({int? giorni}) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      finte.checkIn.adesso = _adesso;
      finte.misure.adesso = _adesso;
      await DietaFinta.carica(finte);
      if (giorni != null) {
        await CheckInFinti.carica(finte, oggi: _adesso(), quantiGiorni: giorni);
      }
      return finte;
    }

    Future<void> apri(
      WidgetTester tester,
      DipendenzeFinte finte, {
      String? pazienteId,
    }) async {
      schermoAlto(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: AndamentoPage(
            dip: finte.dip,
            pazienteId: pazienteId,
            nomePaziente: pazienteId == null ? null : 'Marco',
            adesso: _adesso,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('molti dati: peso, variazione, confronto, grafici, commenti', (
      tester,
    ) async {
      await apri(tester, await dipendenze(giorni: CheckInFinti.giorni));
      expect(find.byKey(const Key('peso-attuale')), findsOneWidget);
      expect(find.textContaining('kg dall\'inizio'), findsOneWidget);
      expect(find.byKey(const Key('aderenza-ultima')), findsOneWidget);
      expect(find.textContaining('punti rispetto'), findsOneWidget);
      expect(find.byKey(const Key('grafico-peso')), findsOneWidget);
      expect(find.byKey(const Key('grafico-aderenza')), findsOneWidget);
      expect(
        find.textContaining('Nessun problema per la pizza'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('apri-storico')), findsOneWidget);
    });

    testWidgets('pochi dati: messaggi al posto dei grafici', (tester) async {
      await apri(tester, await dipendenze(giorni: 3));
      expect(find.text('Prima misura, del 21/11/2026'), findsOneWidget);
      expect(find.byKey(const Key('peso-pochi-dati')), findsOneWidget);
      expect(find.byKey(const Key('aderenza-pochi-dati')), findsOneWidget);
      expect(find.text(TestiAndamento.pochiGiorni), findsOneWidget);
    });

    testWidgets('nessun dato: stati vuoti con messaggio guida', (tester) async {
      await apri(tester, await dipendenze());
      expect(find.text(TestiAndamento.senzaPeso), findsOneWidget);
      expect(find.text(TestiAndamento.senzaCommenti), findsOneWidget);
    });

    testWidgets('SC_GM_1: registro un peso e compare nel grafico', (
      tester,
    ) async {
      final finte = await dipendenze(giorni: 3);
      await apri(tester, finte);
      await tester.tap(find.byKey(const Key('registra-peso')));
      await tester.pumpAndSettle();
      // Valore fuori intervallo: errore sul campo, nulla salvato.
      await tester.enterText(find.byKey(const Key('campo-peso')), '500');
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tra 20 e 300'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('campo-peso')), '73,4');
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('foglio-peso')), findsNothing);
      expect(find.text('73,4 kg'), findsOneWidget);
      // Con due misure il grafico c'è.
      expect(find.byKey(const Key('grafico-peso')), findsOneWidget);
      expect(find.textContaining('-0,6 kg dall\'inizio'), findsOneWidget);
    });

    testWidgets('stesso giorno: chiede di sostituire', (tester) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      for (final valore in ['74', '73,8']) {
        await tester.tap(find.byKey(const Key('registra-peso')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('campo-peso')), valore);
        await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Sostituire il peso?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Sostituisci'));
      await tester.pumpAndSettle();
      final pesi = await finte.misure.pesi(DietaFinta.pazienteId);
      expect(pesi.single.valoreKg, 73.8);
    });

    testWidgets('rete assente al salvataggio: foglio aperto, Riprova', (
      tester,
    ) async {
      final finte = await dipendenze();
      await apri(tester, finte);
      await tester.tap(find.byKey(const Key('registra-peso')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-peso')), '74');
      finte.misure.nonRaggiungibile = true;
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Peso non salvato'), findsOneWidget);
      expect(find.text('74'), findsOneWidget);
      finte.misure.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('foglio-peso')), findsNothing);
    });

    testWidgets('errore di caricamento: Riprova', (tester) async {
      final finte = await dipendenze();
      finte.misure.nonRaggiungibile = true;
      await apri(tester, finte);
      expect(find.text('Riprova'), findsOneWidget);
      finte.misure.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('riepilogo-andamento')), findsOneWidget);
    });

    testWidgets('nutrizionista: registra il peso del paziente in visita', (
      tester,
    ) async {
      final finte = await dipendenze(giorni: CheckInFinti.giorni);
      finte.misure.utenteId = 'nut-1';
      await apri(tester, finte, pazienteId: DietaFinta.pazienteId);
      expect(find.text('Andamento di Marco'), findsOneWidget);
      // Lo storico è del paziente: qui non c'è.
      expect(find.byKey(const Key('apri-storico')), findsNothing);
      await tester.tap(find.byKey(const Key('registra-peso')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-peso')), '72');
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      final pesi = await finte.misure.pesi(DietaFinta.pazienteId);
      expect(pesi.last.valoreKg, 72);
      expect(pesi.last.inseritaDa, 'nut-1');
    });
  });
}
