import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/check_in_finti.dart';
import 'package:cenato/data/finto/check_in_repository_finto.dart';
import 'package:cenato/data/finto/dieta_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/piano_alimentare.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/regole/aderenza.dart';
import 'package:cenato/domain/regole/check_in.dart';
import 'package:cenato/domain/repository/pazienti_repository.dart'
    show ErroreOperazione;
import 'package:cenato/presentation/paziente/oggi_page.dart';

/// Scheda "[MC] Check-in del pasto a quattro stati": UC_GD_1, SD_1,
/// RF_GD_1–RF_GD_4, RNF_U_1, RNF_A_1. Solo repository finti.

/// Lunedì 23/11/2026 alle 12: "oggi" fisso dei test.
DateTime _adesso() => DateTime(2026, 11, 23, 12);

CheckIn _ci(
  String pasto,
  StatoCheckIn stato, {
  DateTime? data,
  String? alternativa,
  String? etichetta,
  String? nota,
}) => CheckIn(
  pastoId: pasto,
  data: data ?? DateTime(2026, 11, 23),
  stato: stato,
  alternativaId: alternativa,
  etichetta: etichetta,
  nota: nota,
);

void main() {
  group('Punti e aderenza (CLAUDE.md regole 1 e 2)', () {
    test('Seguito 1, Alternativa 1, Fuori piano 0,5, Saltato 0', () {
      expect(StatoCheckIn.seguito.punti, 1);
      expect(StatoCheckIn.alternativa.punti, 1);
      expect(StatoCheckIn.fuoriPiano.punti, 0.5);
      expect(StatoCheckIn.saltato.punti, 0);
    });

    test('valori del database (enum stato_checkin)', () {
      for (final s in StatoCheckIn.values) {
        expect(StatoCheckIn.daDb(s.valoreDb), s);
      }
      expect(StatoCheckIn.fuoriPiano.valoreDb, 'fuori_piano');
      expect(() => StatoCheckIn.daDb('boh'), throwsFormatException);
    });

    test('indice = media dei punti dei pasti previsti, non segnato = 0', () {
      // 4 pasti: seguito 1 + fuori piano 0,5 + saltato 0 + non segnato 0.
      final indice = aderenzaGiorno(
        ['a', 'b', 'c', 'd'],
        [
          _ci('a', StatoCheckIn.seguito),
          _ci('b', StatoCheckIn.fuoriPiano, etichetta: 'Pizza'),
          _ci('c', StatoCheckIn.saltato),
        ],
      );
      expect(indice, closeTo(1.5 / 4, 1e-9));
    });

    test('check-in di pasti non previsti non contano; giorno vuoto = null', () {
      expect(aderenzaGiorno(['a'], [_ci('zz', StatoCheckIn.seguito)]), 0);
      expect(
        aderenzaGiorno(const [], [_ci('a', StatoCheckIn.seguito)]),
        isNull,
      );
    });

    test('media di più giorni: i giorni senza indice non contano', () {
      expect(mediaAderenza([1, 0.5, null]), 0.75);
      expect(mediaAderenza([null]), isNull);
    });
  });

  group('Finestra di correzione (RF_GD_3, [DA CONFERMARE])', () {
    test('oggi e ieri sì, l\'altro ieri e domani no', () {
      final adesso = _adesso();
      expect(giorniCorrezioneCheckIn, 1);
      expect(checkInModificabile(DateTime(2026, 11, 23), adesso), isTrue);
      expect(checkInModificabile(DateTime(2026, 11, 22, 23), adesso), isTrue);
      expect(checkInModificabile(DateTime(2026, 11, 21), adesso), isFalse);
      expect(checkInModificabile(DateTime(2026, 11, 24), adesso), isFalse);
    });
  });

  group('Validazione della scelta', () {
    test('Alternativa senza alternativa e Fuori piano vuoto: rifiutati', () {
      expect(validaCheckIn(_ci('a', StatoCheckIn.alternativa)), isNotNull);
      expect(validaCheckIn(_ci('a', StatoCheckIn.fuoriPiano)), isNotNull);
      expect(
        validaCheckIn(_ci('a', StatoCheckIn.fuoriPiano, nota: 'Panino')),
        isNull,
      );
      expect(
        validaCheckIn(_ci('a', StatoCheckIn.seguito, alternativa: 'x')),
        isNotNull,
      );
      expect(
        validaCheckIn(_ci('a', StatoCheckIn.saltato, nota: 'x' * 141)),
        contains('140'),
      );
    });
  });

  group('Repository finto (una riga per pasto e giorno)', () {
    test('il secondo invio corregge la stessa riga, non la duplica', () async {
      final r = CheckInRepositoryFinto(adesso: _adesso);
      var avvisi = 0;
      r.addListener(() => avvisi++);
      final primo = await r.registra('p1', _ci('a', StatoCheckIn.seguito));
      final secondo = await r.registra(
        'p1',
        _ci('a', StatoCheckIn.saltato, nota: 'Di corsa'),
      );
      expect(secondo.id, primo.id);
      final righe = await r.delGiorno('p1', DateTime(2026, 11, 23));
      expect(righe, hasLength(1));
      expect(righe.single.stato, StatoCheckIn.saltato);
      expect(avvisi, 2);
    });

    test('correzione oltre il termine: rifiutata con il motivo', () async {
      final r = CheckInRepositoryFinto(adesso: _adesso);
      expect(
        () => r.registra(
          'p1',
          _ci('a', StatoCheckIn.seguito, data: DateTime(2026, 11, 20)),
        ),
        throwsA(
          isA<ErroreOperazione>().having(
            (e) => e.codice,
            'codice',
            'correzione_scaduta',
          ),
        ),
      );
    });

    test('rete assente: errore e nulla salvato', () async {
      final r = CheckInRepositoryFinto(adesso: _adesso)
        ..nonRaggiungibile = true;
      await expectLater(
        r.registra('p1', _ci('a', StatoCheckIn.seguito)),
        throwsA(isA<ErroreOperazione>()),
      );
      r.nonRaggiungibile = false;
      expect(await r.delGiorno('p1', DateTime(2026, 11, 23)), isEmpty);
      expect(r.salvataggi, 0);
    });

    test('dati di prova: 35 giorni, ieri a metà, oggi vuoto', () async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      await DietaFinta.carica(finte);
      await CheckInFinti.carica(finte, oggi: _adesso());
      final righe = finte.checkIn.righeDi(DietaFinta.pazienteId);
      expect(righe.length, greaterThan(100));
      expect(
        righe.where((c) => soloData(c.data) == DateTime(2026, 11, 22)),
        hasLength(2),
      );
      expect(
        righe.where((c) => soloData(c.data) == DateTime(2026, 11, 23)),
        isEmpty,
      );
      // Ogni alternativa dei dati di prova è tra quelle del suo pasto.
      for (final c in righe.where((c) => c.stato == StatoCheckIn.alternativa)) {
        expect(validaCheckIn(c), isNull);
      }
    });
  });

  group('Sezione Oggi (UC_GD_1)', () {
    void schermoAlto(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
    }

    Future<DipendenzeFinte> dipendenze({bool conPiano = true}) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      finte.checkIn.adesso = _adesso;
      await DietaFinta.carica(finte, conPiano: conPiano);
      return finte;
    }

    Future<void> apri(WidgetTester tester, DipendenzeFinte finte) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaCenato(),
          home: OggiPage(dip: finte.dip, adesso: _adesso),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Pasti di lunedì nel piano di prova.
    Future<List<PastoPiano>> pastiLunedi(DipendenzeFinte f) async =>
        (await f.piani.corrente(DietaFinta.pazienteId))!.giorno(1)!.pasti;

    Finder statoDi(PastoPiano p, StatoCheckIn s) => find.descendant(
      of: find.byKey(Key('pasto-${p.chiave}')),
      matching: find.byKey(Key('stato-${s.valoreDb}')),
    );

    testWidgets('senza piano: stato vuoto, nessun errore', (tester) async {
      await apri(tester, await dipendenze(conPiano: false));
      expect(find.byKey(const Key('oggi-senza-piano')), findsOneWidget);
      expect(find.text(TestiOggi.senzaPianoTitolo), findsOneWidget);
    });

    testWidgets('giorno del piano senza pasti: stato vuoto', (tester) async {
      final finte = DipendenzeFinte(ruolo: Ruolo.paziente);
      // Piano con il solo martedì: lunedì non ha pasti.
      await finte.piani.salva(
        DietaFinta.pazienteId,
        PianoAlimentare(
          dataInizio: DateTime(2026, 11, 16),
          giorni: [DietaFinta.piano().giorno(2)!],
        ),
      );
      await apri(tester, finte);
      expect(find.byKey(const Key('oggi-senza-pasti')), findsOneWidget);
    });

    testWidgets('SC_GD_1: Seguito con un tocco, riepilogo aggiornato', (
      tester,
    ) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final pasti = await pastiLunedi(finte);
      expect(find.text('0 di 4 pasti segnati'), findsOneWidget);
      await tester.tap(statoDi(pasti[0], StatoCheckIn.seguito));
      await tester.pumpAndSettle();
      expect(finte.checkIn.salvataggi, 1);
      expect(find.text('1 di 4 pasti segnati'), findsOneWidget);
      final righe = await finte.checkIn.delGiorno(
        DietaFinta.pazienteId,
        _adesso(),
      );
      expect(righe.single.stato, StatoCheckIn.seguito);
      expect(righe.single.pastoId, pasti[0].chiave);
    });

    testWidgets('SC_GD_2: Alternativa mostra solo quelle del piano', (
      tester,
    ) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final colazione = (await pastiLunedi(finte))[0];
      final prevista = colazione.voci[1].alternative.single;
      await tester.tap(statoDi(colazione, StatoCheckIn.alternativa));
      await tester.pumpAndSettle();
      // Nessun campo di testo: si sceglie e basta (RF_GD_2).
      expect(find.byKey(const Key('foglio-alternative')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('foglio-alternative')),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );
      expect(find.byType(ListTile), findsOneWidget);
      await tester.tap(find.byKey(Key('alternativa-${prevista.id}')));
      await tester.pumpAndSettle();
      final righe = await finte.checkIn.delGiorno(
        DietaFinta.pazienteId,
        _adesso(),
      );
      expect(righe.single.stato, StatoCheckIn.alternativa);
      expect(righe.single.alternativaId, prevista.id);
      expect(
        find.textContaining('Hai scelto Fette biscottate'),
        findsOneWidget,
      );
    });

    testWidgets('pasto senza alternative: "Alternativa" disattivato', (
      tester,
    ) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final spuntino = (await pastiLunedi(finte))[1];
      final chip = tester.widget<ChoiceChip>(
        statoDi(spuntino, StatoCheckIn.alternativa),
      );
      expect(chip.onSelected, isNull);
    });

    testWidgets('SC_GD_3: Fuori piano con nota breve', (tester) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final pranzo = (await pastiLunedi(finte))[2];
      await tester.tap(statoDi(pranzo, StatoCheckIn.fuoriPiano));
      await tester.pumpAndSettle();
      // Senza nota non si salva.
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Salva'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(const Key('campo-nota')), 'Pizza');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Salva'));
      await tester.pumpAndSettle();
      final righe = await finte.checkIn.delGiorno(
        DietaFinta.pazienteId,
        _adesso(),
      );
      expect(righe.single.stato, StatoCheckIn.fuoriPiano);
      expect(righe.single.nota, 'Pizza');
    });

    testWidgets('Saltato chiede conferma (UC_GD_1, 3.7), nota facoltativa', (
      tester,
    ) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final cena = (await pastiLunedi(finte))[3];
      await tester.tap(statoDi(cena, StatoCheckIn.saltato));
      await tester.pumpAndSettle();
      expect(finte.checkIn.salvataggi, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Conferma'));
      await tester.pumpAndSettle();
      expect(finte.checkIn.salvataggi, 1);
    });

    testWidgets('correzione: toccare un altro stato aggiorna la stessa riga', (
      tester,
    ) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final colazione = (await pastiLunedi(finte))[0];
      await tester.tap(statoDi(colazione, StatoCheckIn.seguito));
      await tester.pumpAndSettle();
      await tester.tap(statoDi(colazione, StatoCheckIn.saltato));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Conferma'));
      await tester.pumpAndSettle();
      final righe = await finte.checkIn.delGiorno(
        DietaFinta.pazienteId,
        _adesso(),
      );
      expect(righe, hasLength(1));
      expect(righe.single.stato, StatoCheckIn.saltato);
      // Ritoccare lo stato già salvato non reinvia nulla.
      await tester.tap(statoDi(colazione, StatoCheckIn.saltato));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Conferma'));
      await tester.pumpAndSettle();
      expect(finte.checkIn.salvataggi, 2);
    });

    testWidgets('ieri: si vedono i pasti di ieri e si possono correggere', (
      tester,
    ) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await CheckInFinti.carica(finte, oggi: _adesso());
      await apri(tester, finte);
      await tester.tap(find.text(TestiOggi.ieri));
      await tester.pumpAndSettle();
      // Domenica nei dati di prova: 2 pasti su 4 già segnati.
      expect(find.text('2 di 4 pasti segnati ieri'), findsOneWidget);
      final domenica = (await finte.piani.corrente(DietaFinta.pazienteId))!
          .giorno(7)!
          .pasti;
      await tester.tap(statoDi(domenica[3], StatoCheckIn.seguito));
      await tester.pumpAndSettle();
      expect(find.text('3 di 4 pasti segnati ieri'), findsOneWidget);
    });

    testWidgets('rete assente (RNF_A_1): avviso, non registrato, Riprova '
        'con la stessa scelta', (tester) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final colazione = (await pastiLunedi(finte))[0];
      finte.checkIn.nonRaggiungibile = true;
      await tester.tap(statoDi(colazione, StatoCheckIn.seguito));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messaggio-errore')), findsOneWidget);
      expect(find.textContaining('Hai scelto «Seguito»'), findsOneWidget);
      // Non risulta segnato.
      expect(find.text('0 di 4 pasti segnati'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(statoDi(colazione, StatoCheckIn.seguito))
            .selected,
        isFalse,
      );
      finte.checkIn.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messaggio-errore')), findsNothing);
      expect(find.text('1 di 4 pasti segnati'), findsOneWidget);
      expect(finte.checkIn.salvataggi, 1);
    });

    testWidgets('niente doppio invio mentre si salva', (tester) async {
      schermoAlto(tester);
      final finte = await dipendenze();
      await apri(tester, finte);
      final colazione = (await pastiLunedi(finte))[0];
      finte.checkIn.ritardo = const Duration(seconds: 1);
      await tester.tap(statoDi(colazione, StatoCheckIn.seguito));
      // Prima che il salvataggio finisca i pulsanti sono disattivati.
      await tester.pump();
      expect(
        tester
            .widget<ChoiceChip>(statoDi(colazione, StatoCheckIn.seguito))
            .onSelected,
        isNull,
      );
      // Un secondo tocco durante l'attesa non fa nulla.
      await tester.tap(statoDi(colazione, StatoCheckIn.seguito));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(finte.checkIn.salvataggi, 1);
    });

    testWidgets('errore di caricamento: Riprova', (tester) async {
      final finte = await dipendenze();
      finte.collegamento.nonRaggiungibile = true;
      await apri(tester, finte);
      expect(find.text('Riprova'), findsOneWidget);
      finte.collegamento.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('riepilogo-oggi')), findsOneWidget);
    });
  });
}
