import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/core/router/rotte.dart';
import 'package:cenato/core/tema/tema.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/modelli/visita.dart';
import 'package:cenato/presentation/nutrizionista/calendario_page.dart';
import 'package:cenato/presentation/nutrizionista/dettaglio_paziente_page.dart';
import 'package:cenato/presentation/nutrizionista/disponibilita_page.dart';

/// Schede "[RM] Disponibilità del nutrizionista e finestra di prenotazione" e
/// "[RM] Calendario del nutrizionista" (UC_GV_1, UC_GV_3, UC_GV_4, RF_GV_1-7).
void main() {
  // Lunedì 14/12/2026, le 09:00 a Roma (08:00 UTC).
  final adesso = DateTime.utc(2026, 12, 14, 8);
  DateTime roma(int giorno, int ora, [int min = 0]) =>
      DateTime.utc(2026, 12, giorno, ora - 1, min);

  const lunedi = FasciaOraria(giorno: 1, inizioMin: 9 * 60, fineMin: 13 * 60);
  const orario = DisponibilitaSettimanale(durataMin: 60, fasce: [lunedi]);

  Future<DipendenzeFinte> monta(
    WidgetTester tester,
    Widget Function(DipendenzeFinte) pagina, {
    DisponibilitaSettimanale? disponibilita = orario,
    void Function(DipendenzeFinte)? prepara,
  }) async {
    tester.view.physicalSize = const Size(390, 1800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
    finte.agenda.adesso = () => adesso;
    if (disponibilita != null) finte.agenda.impostaDisponibilita(disponibilita);
    prepara?.call(finte);
    await tester.pumpWidget(
      MaterialApp(theme: temaCenato(), home: pagina(finte)),
    );
    await tester.pumpAndSettle();
    return finte;
  }

  /// Testo dentro la vista (esclude l'etichetta del filtro paziente).
  Finder inVista(String testo) => find.descendant(
    of: find.byKey(const Key('vista-settimanale')),
    matching: find.text(testo),
  );

  Widget calendario(DipendenzeFinte f, {String? paziente}) =>
      CalendarioPage(dip: f.dip, pazienteId: paziente, adesso: () => adesso);

  group('Calendario (UC_GV_1, RF_GV_1, RF_GV_2)', () {
    testWidgets('senza disponibilità né visite: stato vuoto con il rimando', (
      tester,
    ) async {
      await monta(tester, calendario, disponibilita: null);
      expect(
        find.textContaining('Nessuna visita: imposta la disponibilità'),
        findsOneWidget,
      );
      expect(find.text('Imposta la disponibilità'), findsOneWidget);
    });

    testWidgets('la settimana mostra visite per stato e slot liberi', (
      tester,
    ) async {
      await monta(
        tester,
        calendario,
        prepara: (f) {
          f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 11));
          f.agenda.precarica(
            pazienteId: 'p2',
            inizio: roma(21, 9),
            stato: StatoVisita.prenotata,
          );
        },
      );
      expect(find.text('Dicembre 2026'), findsNothing);
      expect(find.textContaining('14 dic'), findsWidgets);
      // Oggi alle 09:00: restano 10:00 e 12:00 (11:00 è occupato, 09:00 è
      // già iniziato).
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
      expect(find.text('09:00'), findsNothing);
      expect(find.text('11:00–12:00'), findsOneWidget);
      expect(find.text('Marco'), findsOneWidget);
      expect(find.text('Fissata'), findsOneWidget);
      // La settimana dopo c'è la visita prenotata dal paziente.
      await tester.tap(find.byKey(const Key('successivo')));
      await tester.pumpAndSettle();
      expect(find.text('Prenotata dal paziente'), findsOneWidget);
      expect(find.text('Sara'), findsOneWidget);
    });

    testWidgets('un tocco su uno slot fissa la visita al paziente scelto', (
      tester,
    ) async {
      final f = await monta(tester, calendario);
      await tester.tap(find.text('10:00'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fissa-visita-sheet')), findsOneWidget);
      // Senza paziente scelto non si salva.
      await tester.tap(find.byKey(const Key('conferma-visita')));
      await tester.pumpAndSettle();
      expect(find.text('Scegli il paziente.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('scelta-paziente-p1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conferma-visita')));
      await tester.pumpAndSettle();

      expect(f.agenda.tutte, hasLength(1));
      expect(f.agenda.tutte.single.pazienteId, 'p1');
      expect(f.agenda.tutte.single.stato, StatoVisita.fissata);
      expect(f.agenda.tutte.single.inizio.toUtc(), roma(14, 10));
      expect(find.text('Visita salvata.'), findsOneWidget);
      expect(find.text('Marco'), findsOneWidget);
      // Lo slot occupato non è più libero.
      expect(find.text('10:00'), findsNothing);
    });

    testWidgets('paziente con visita futura: si offre di spostarla (SCD_2)', (
      tester,
    ) async {
      final f = await monta(
        tester,
        calendario,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 11)),
      );
      await tester.tap(find.text('12:00'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scelta-paziente-p1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conferma-visita')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dialogo-sposta-esistente')), findsOneWidget);
      await tester.tap(find.byKey(const Key('conferma-sposta-esistente')));
      await tester.pumpAndSettle();
      expect(f.agenda.tutte, hasLength(1));
      expect(f.agenda.tutte.single.inizio.toUtc(), roma(14, 12));
    });

    testWidgets('dettaglio: annulla con conferma, lo slot torna libero', (
      tester,
    ) async {
      final f = await monta(
        tester,
        calendario,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 11)),
      );
      expect(find.text('11:00'), findsNothing);
      await tester.tap(find.text('Marco'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dettaglio-visita')), findsOneWidget);
      await tester.tap(find.byKey(const Key('azione-annulla')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conferma-annulla-visita')));
      await tester.pumpAndSettle();
      expect(f.agenda.tutte.single.stato, StatoVisita.annullata);
      expect(find.text('Visita annullata.'), findsOneWidget);
      expect(find.text('11:00'), findsOneWidget);
      // Resta visibile, barrata, come "Annullata".
      expect(find.text('Annullata'), findsOneWidget);
    });

    testWidgets('dettaglio: sposta una visita su un altro slot libero', (
      tester,
    ) async {
      final f = await monta(
        tester,
        calendario,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 11)),
      );
      await tester.tap(find.text('Marco'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('azione-sposta')));
      await tester.pumpAndSettle();
      expect(find.text('Sposta visita'), findsWidgets);
      // Orario già occupato da un'altra visita: errore leggibile, i dati
      // restano e "Riprova" ritenta.
      f.agenda.occupatiDaAltri.add(Intervallo(roma(14, 11), roma(14, 12)));
      await tester.tap(find.byKey(const Key('conferma-visita')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messaggio-errore')), findsOneWidget);
      expect(find.byKey(const Key('fissa-visita-sheet')), findsOneWidget);
      f.agenda.occupatiDaAltri.clear();
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(f.agenda.tutte.single.inizio.toUtc(), roma(14, 11));
      expect(find.text('Visita spostata.'), findsOneWidget);
    });

    testWidgets('visita iniziata: "Segna svolta" e poi è Svolta', (
      tester,
    ) async {
      final f = await monta(
        tester,
        calendario,
        prepara: (f) =>
            f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 8, 30)),
      );
      await tester.tap(find.text('Marco'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('azione-svolta')), findsOneWidget);
      await tester.tap(find.byKey(const Key('azione-svolta')));
      await tester.pumpAndSettle();
      expect(f.agenda.tutte.single.stato, StatoVisita.svolta);
      expect(find.text('Svolta'), findsOneWidget);
    });

    testWidgets('filtro paziente: solo le sue visite', (tester) async {
      await monta(
        tester,
        calendario,
        prepara: (f) {
          f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 11));
          f.agenda.precarica(pazienteId: 'p2', inizio: roma(14, 12));
        },
      );
      expect(inVista('Marco'), findsOneWidget);
      expect(inVista('Sara'), findsOneWidget);
      await tester.tap(find.byKey(const Key('filtro-paziente')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filtro-p2')));
      await tester.pumpAndSettle();
      expect(inVista('Marco'), findsNothing);
      expect(inVista('Sara'), findsOneWidget);
    });

    testWidgets('filtro iniziale dalla scheda del paziente', (tester) async {
      await monta(
        tester,
        (f) => calendario(f, paziente: 'p1'),
        prepara: (f) {
          f.agenda.precarica(pazienteId: 'p1', inizio: roma(14, 11));
          f.agenda.precarica(pazienteId: 'p2', inizio: roma(14, 12));
        },
      );
      expect(inVista('Marco'), findsWidgets);
      expect(inVista('Sara'), findsNothing);
    });

    testWidgets('vista mensile: conteggio per giorno e salto alla settimana', (
      tester,
    ) async {
      await monta(
        tester,
        calendario,
        prepara: (f) {
          f.agenda.precarica(pazienteId: 'p1', inizio: roma(21, 11));
          f.agenda.precarica(pazienteId: 'p2', inizio: roma(21, 12));
        },
      );
      await tester.tap(find.byKey(const Key('vista-mese')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vista-mensile')), findsOneWidget);
      expect(find.text('dicembre 2026'), findsOneWidget);
      final cella = find.byKey(const Key('cella-2026-12-21'));
      expect(cella, findsOneWidget);
      expect(
        find.descendant(of: cella, matching: find.text('2')),
        findsOneWidget,
      );
      await tester.tap(cella);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vista-settimanale')), findsOneWidget);
      expect(find.text('Marco'), findsOneWidget);
      expect(find.text('Sara'), findsOneWidget);
    });

    testWidgets('errore di rete: "Riprova" e poi il calendario', (
      tester,
    ) async {
      final f = await monta(
        tester,
        calendario,
        prepara: (f) => f.agenda.nonRaggiungibile = true,
      );
      expect(find.text('Riprova'), findsOneWidget);
      f.agenda.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.text('10:00'), findsOneWidget);
    });
  });

  group('Disponibilità (UC_GV_3, RF_GV_6)', () {
    Future<DipendenzeFinte> montaDisp(
      WidgetTester tester, {
      DisponibilitaSettimanale? iniziale,
      bool primoAccesso = false,
    }) async {
      tester.view.physicalSize = const Size(390, 2400) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      if (iniziale != null) finte.agenda.impostaDisponibilita(iniziale);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('PROFILO')),
            routes: [
              GoRoute(
                path: 'disp',
                builder: (_, _) =>
                    DisponibilitaPage(dip: finte.dip, adesso: () => adesso),
              ),
            ],
          ),
          GoRoute(
            path: Rotte.nutPazienti,
            builder: (_, _) => const Scaffold(body: Text('PAZIENTI')),
          ),
          GoRoute(
            path: Rotte.nutProfilo,
            builder: (_, _) => const Scaffold(body: Text('PROFILO')),
          ),
        ],
        initialLocation: '/disp',
      );
      await tester.pumpWidget(
        MaterialApp.router(theme: temaCenato(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      return finte;
    }

    testWidgets('mostra l\'avviso che le visite fissate non si spostano', (
      tester,
    ) async {
      await montaDisp(tester);
      expect(find.text('Quando ricevi?'), findsOneWidget);
      expect(find.byKey(const Key('avviso-visite-fissate')), findsOneWidget);
      expect(
        find.textContaining('non sposta le visite già fissate'),
        findsOneWidget,
      );
    });

    testWidgets('aggiungere una fascia genera gli slot e si salva', (
      tester,
    ) async {
      final f = await montaDisp(tester);
      expect(find.textContaining('Nessuno slot'), findsOneWidget);
      await tester.tap(find.byKey(const Key('aggiungi-fascia-1')));
      await tester.pumpAndSettle();
      // 9:00-13:00 con visite da 45 minuti: 5 slot (l'ultimo incompleto no).
      expect(find.text('5 slot'), findsOneWidget);
      expect(find.byKey(const Key('anteprima-slot')), findsOneWidget);
      await tester.tap(find.text('60 min'));
      await tester.pumpAndSettle();
      expect(find.text('4 slot'), findsOneWidget);
      await tester.tap(find.byKey(const Key('salva-disponibilita')));
      await tester.pumpAndSettle();
      final d = await f.agenda.disponibilita();
      expect(d.durataMin, 60);
      expect(d.fasce, hasLength(1));
      expect(d.fasce.single.inizioTesto, '09:00');
    });

    testWidgets('fasce sovrapposte: errore e salvataggio disabilitato', (
      tester,
    ) async {
      await montaDisp(
        tester,
        iniziale: const DisponibilitaSettimanale(
          fasce: [
            FasciaOraria(giorno: 2, inizioMin: 9 * 60, fineMin: 12 * 60),
            FasciaOraria(giorno: 2, inizioMin: 11 * 60, fineMin: 14 * 60),
          ],
        ),
      );
      expect(find.byKey(const Key('errore-fasce')), findsOneWidget);
      expect(find.textContaining('sovrapporsi'), findsOneWidget);
      final salva = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('salva-disponibilita')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(salva.onPressed, isNull);
      // Tolta una fascia l'errore sparisce.
      await tester.tap(find.byKey(const Key('fascia-2-1-elimina')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('errore-fasce')), findsNothing);
    });

    testWidgets('errore di rete: "Riprova" senza perdere ciò che è inserito', (
      tester,
    ) async {
      final f = await montaDisp(tester, iniziale: orario);
      f.agenda.nonRaggiungibile = true;
      await tester.tap(find.byKey(const Key('aggiungi-fascia-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('salva-disponibilita')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messaggio-errore')), findsOneWidget);
      // Le due fasce sono ancora lì.
      expect(find.byKey(const Key('fascia-3-0-inizio')), findsOneWidget);
      expect(find.byKey(const Key('fascia-1-0-inizio')), findsOneWidget);
      f.agenda.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect((await f.agenda.disponibilita()).fasce, hasLength(2));
    });
  });

  group('Finestra di prenotazione (UC_GV_4, RF_GV_7)', () {
    testWidgets('dalla scheda del paziente: non impostata, poi salvata', (
      tester,
    ) async {
      final f = await monta(
        tester,
        (f) => DettaglioPazientePage(
          dip: f.dip,
          pazienteId: 'p1',
          adesso: () => adesso,
        ),
      );
      await tester.ensureVisible(find.byKey(const Key('scheda-visite')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('scheda-visite')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('finestra-prenotazione')), findsOneWidget);
      expect(find.textContaining('Non impostata'), findsOneWidget);
      await tester.tap(find.byKey(const Key('modifica-finestra')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('salva-finestra')));
      await tester.pumpAndSettle();
      final finestra = await f.agenda.finestra('p1');
      expect(finestra, isNotNull);
      expect(find.byKey(const Key('finestra-testo')), findsOneWidget);
      expect(find.textContaining('Non impostata'), findsNothing);
    });
  });
}
