import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/data/finto/dashboard_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/paziente.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/regole/commenti.dart';
import 'package:cenato/domain/repository/pazienti_repository.dart';
import 'package:cenato/main.dart';

/// Scheda "[RM] Commento a un check-in (nutrizionista)" (UC_GC_1, SC_GC_1,
/// SD_3, RF_GC_1, RF_GN_6).
void main() {
  group('regole', () {
    test('testo: vuoto, troppo lungo, giusto', () {
      expect(validaCommento('   '), isNotNull);
      expect(validaCommento('a' * (lunghezzaMassimaCommento + 1)), isNotNull);
      expect(validaCommento('a' * lunghezzaMassimaCommento), isNull);
      expect(validaCommento(' Ottimo lavoro! '), isNull);
    });

    test('modifica entro 15 minuti (bordo escluso)', () {
      final t0 = DateTime(2026, 12, 4, 10);
      expect(
        commentoModificabile(t0, t0.add(const Duration(minutes: 14))),
        isTrue,
      );
      expect(
        commentoModificabile(
          t0,
          t0.add(const Duration(minutes: 14, seconds: 59)),
        ),
        isTrue,
      );
      expect(
        commentoModificabile(t0, t0.add(const Duration(minutes: 15))),
        isFalse,
      );
    });
  });

  group('repository finto', () {
    late DipendenzeFinte finte;
    late DateTime adesso;
    late String checkInId;

    setUp(() async {
      finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      adesso = DateTime(2026, 12, 4, 10);
      finte.checkIn.adesso = () => adesso;
      finte.checkIn.precarica('p1', [
        CheckIn(
          pastoId: 'cena',
          data: DateTime(2026, 12, 3),
          stato: StatoCheckIn.fuoriPiano,
          etichetta: 'Pizza',
        ),
      ]);
      checkInId = finte.checkIn.righeDi('p1').single.id!;
    });

    test('crea il commento, lo ritrova e crea la notifica', () async {
      var avvisi = 0;
      finte.commenti.addListener(() => avvisi++);
      final c = await finte.commenti.crea(checkInId, '  Ottimo lavoro!  ');
      expect(c.testo, 'Ottimo lavoro!');
      expect(finte.checkIn.commento(c.id!)?.checkInId, checkInId);
      expect(finte.commenti.notifiche.single.pazienteId, 'p1');
      expect(avvisi, 1);
      final recenti = await finte.checkIn.ultimiCommenti('p1');
      expect(recenti.single.testo, 'Ottimo lavoro!');
    });

    test('testo vuoto o troppo lungo: errore, niente notifica', () async {
      await expectLater(
        finte.commenti.crea(checkInId, ''),
        throwsA(isA<ErroreOperazione>()),
      );
      await expectLater(
        finte.commenti.crea(checkInId, 'x' * 501),
        throwsA(isA<ErroreOperazione>()),
      );
      expect(finte.commenti.notifiche, isEmpty);
    });

    test('modifica entro 15 minuti, poi no', () async {
      final c = await finte.commenti.crea(checkInId, 'Bene');
      adesso = adesso.add(const Duration(minutes: 10));
      final m = await finte.commenti.modifica(c.id!, 'Molto bene');
      expect(m.testo, 'Molto bene');
      expect(m.creatoIl, c.creatoIl);
      adesso = adesso.add(const Duration(minutes: 6));
      await expectLater(
        finte.commenti.modifica(c.id!, 'Troppo tardi'),
        throwsA(
          isA<ErroreOperazione>().having(
            (e) => e.codice,
            'codice',
            'modifica_scaduta',
          ),
        ),
      );
    });

    test('paziente archiviato: non si commenta', () async {
      final i = finte.dati.pazienti.indexWhere((p) => p.id == 'p1');
      finte.dati.pazienti[i] = const PazienteElenco(
        id: 'p1',
        nome: 'Marco',
        stato: StatoPaziente.archiviato,
      );
      await expectLater(
        finte.commenti.crea(checkInId, 'Ciao'),
        throwsA(isA<ErroreOperazione>()),
      );
    });

    test('rete assente: errore "rete"', () async {
      finte.commenti.nonRaggiungibile = true;
      await expectLater(
        finte.commenti.crea(checkInId, 'Ciao'),
        throwsA(
          isA<ErroreOperazione>().having((e) => e.codice, 'codice', 'rete'),
        ),
      );
    });
  });

  group('dal dettaglio paziente', () {
    Finder voce() => find
        .byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('voce-'),
        )
        .first;

    Future<DipendenzeFinte> apri(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4800);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      await DashboardFinta.carica(finte);
      await tester.pumpWidget(CenatoApp(dip: finte.dip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marco'));
      await tester.pumpAndSettle();
      await tester.tap(voce());
      await tester.pumpAndSettle();
      return finte;
    }

    testWidgets('frase rapida, invio, commento visibile con la data', (
      tester,
    ) async {
      final finte = await apri(tester);
      expect(find.text('Scrivi un commento'), findsOneWidget);
      // Vuoto: messaggio, niente invio.
      await tester.tap(find.byKey(const Key('invia-commento')));
      await tester.pumpAndSettle();
      expect(find.text('Scrivi un commento.'), findsOneWidget);

      await tester.tap(find.text('Ottimo lavoro!'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('invia-commento')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Commento inviato'), findsOneWidget);
      expect(finte.commenti.notifiche, hasLength(1));
      // Ricaricato lo storico: il commento compare sotto il check-in.
      expect(find.byKey(const Key('commento-storico')), findsOneWidget);
      expect(find.textContaining('Tu, '), findsOneWidget);

      // Riaprendo: il commento c'è e si può modificare (entro 15 minuti).
      await tester.tap(voce());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('commento-esistente')), findsOneWidget);
      await tester.tap(find.byKey(const Key('modifica-commento')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('campo-commento')),
        'Ottimo lavoro, continua così!',
      );
      await tester.tap(find.byKey(const Key('invia-commento')));
      await tester.pumpAndSettle();
      expect(find.text('Commento modificato.'), findsOneWidget);
      expect(finte.commenti.notifiche, hasLength(1));

      // Nella scheda Commenti.
      await tester.ensureVisible(find.byKey(const Key('scheda-commenti')));
      await tester.tap(find.byKey(const Key('scheda-commenti')));
      await tester.pumpAndSettle();
      expect(find.text('Ottimo lavoro, continua così!'), findsOneWidget);
    });

    testWidgets('rete assente: Riprova senza perdere il testo', (tester) async {
      final finte = await apri(tester);
      finte.commenti.nonRaggiungibile = true;
      await tester.enterText(
        find.byKey(const Key('campo-commento')),
        'Proviamo a cambiare la cena?',
      );
      await tester.tap(find.byKey(const Key('invia-commento')));
      await tester.pumpAndSettle();
      expect(find.text('Riprova'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('campo-commento')))
            .controller!
            .text,
        'Proviamo a cambiare la cena?',
      );
      finte.commenti.nonRaggiungibile = false;
      await tester.tap(find.byKey(const Key('invia-commento')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Commento inviato'), findsOneWidget);
      expect(finte.commenti.notifiche, hasLength(1));
    });
  });
}
