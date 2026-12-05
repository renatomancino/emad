import 'package:flutter_test/flutter_test.dart';
import 'package:cenato/presentation/paziente/storico_page.dart'
    show TestiStorico;
import 'package:cenato/presentation/paziente/andamento_page.dart'
    show TestiAndamento;
import 'package:material_ui/material_ui.dart';

import 'package:cenato/data/finto/dashboard_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/paziente.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/main.dart';

/// Scheda "[RM] Dettaglio paziente (nutrizionista)" (UC_GAD_2, SC_GAD_1,
/// RF_GAD_3, RF_GV_3, NP_2_NUT), con i dati finti della dashboard: Marco
/// verde, Paolo rosso, Chiara appena collegata, Luca archiviato.
void main() {
  Future<DipendenzeFinte> avvia(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
    await DashboardFinta.carica(finte);
    await tester.pumpWidget(CenatoApp(dip: finte.dip));
    await tester.pumpAndSettle();
    return finte;
  }

  Future<void> apri(WidgetTester tester, String nome) async {
    await tester.tap(find.text(nome));
    await tester.pumpAndSettle();
  }

  Future<void> scheda(WidgetTester tester, String nome) async {
    // Le schede scorrono in orizzontale.
    await tester.ensureVisible(find.byKey(Key('scheda-$nome')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('scheda-$nome')));
    await tester.pumpAndSettle();
  }

  testWidgets('paziente verde: intestazione e tutte le sezioni', (
    tester,
  ) async {
    await avvia(tester);
    await apri(tester, 'Marco');
    expect(find.byKey(const Key('semaforo-verde')), findsOneWidget);
    expect(find.text('Ultimo check-in: ieri'), findsOneWidget);
    expect(find.textContaining('Ultima visita: '), findsOneWidget);
    expect(find.text('Nessuna visita fissata'), findsOneWidget);

    // Check-in: elenco per giorno con gli stati e il fuori piano.
    expect(find.textContaining('Aderenza '), findsWidgets);
    expect(find.text('Seguito'), findsWidgets);

    await scheda(tester, 'andamento');
    expect(find.byKey(const Key('registra-peso')), findsOneWidget);

    await scheda(tester, 'commenti');
    expect(find.text('Nessun commento'), findsOneWidget);

    await scheda(tester, 'piano');
    expect(find.textContaining('in vigore dal'), findsOneWidget);
    expect(find.text('Modifica piano'), findsOneWidget);

    await scheda(tester, 'visite');
    expect(find.text('Prossima visita'), findsOneWidget);
    expect(find.text('Fissa visita'), findsOneWidget);

    // Il semaforo si spiega al tocco: si riporta in vista l'intestazione
    // trascinando in giù sulla barra delle schede.
    await tester.drag(
      find.byKey(const Key('scheda-visite')),
      const Offset(0, 800),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('semaforo-verde')));
    await tester.pumpAndSettle();
    expect(find.text('Come leggere il semaforo'), findsOneWidget);
  });

  testWidgets('paziente rosso: semaforo e commento del nutrizionista', (
    tester,
  ) async {
    await avvia(tester);
    await apri(tester, 'Paolo');
    expect(find.byKey(const Key('semaforo-rosso')), findsOneWidget);
    expect(find.textContaining('Prossima visita: '), findsOneWidget);
    await scheda(tester, 'commenti');
    expect(find.textContaining('il pranzo salta spesso'), findsOneWidget);
    await scheda(tester, 'visite');
    // Una sola visita futura: "Fissa visita" disattivato.
    final fissa = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Fissa visita'),
    );
    expect(fissa.onPressed, isNull);
  });

  testWidgets('paziente appena collegato: stati vuoti che guidano', (
    tester,
  ) async {
    await avvia(tester);
    await apri(tester, 'Chiara');
    expect(find.byKey(const Key('semaforo-nessunDato')), findsOneWidget);
    expect(find.text('Nessun check-in'), findsOneWidget);
    expect(
      find.textContaining('imposta gli obiettivi e il piano'),
      findsOneWidget,
    );
    await scheda(tester, 'piano');
    expect(find.text('Nessun piano assegnato'), findsOneWidget);
    expect(find.text('Crea il piano'), findsOneWidget);
  });

  testWidgets('paziente archiviato: sola lettura, solo Riattiva', (
    tester,
  ) async {
    final finte = await avvia(tester);
    await tester.tap(find.text('Archiviati'));
    await tester.pumpAndSettle();
    await apri(tester, 'Luca');
    expect(find.byKey(const Key('azioni-rapide')), findsNothing);
    expect(find.byKey(const Key('semaforo-nessunDato')), findsNothing);
    expect(find.textContaining('sola lettura'), findsOneWidget);
    // Stato vuoto senza inviti a piano e obiettivi (non modificabili).
    expect(find.text(TestiStorico.vuotoArchiviato), findsOneWidget);
    expect(find.textContaining('imposta gli obiettivi'), findsNothing);
    await scheda(tester, 'andamento');
    expect(find.byKey(const Key('registra-peso')), findsNothing);
    // Niente "Tocca Registra peso" e niente "0%" senza check-in.
    expect(find.text(TestiAndamento.senzaPesoSolaLettura), findsOneWidget);
    expect(find.byKey(const Key('aderenza-senza-check-in')), findsOneWidget);
    expect(find.byKey(const Key('aderenza-ultima')), findsNothing);
    await scheda(tester, 'piano');
    expect(find.text('Modifica piano'), findsNothing);
    await scheda(tester, 'visite');
    expect(find.text('Fissa visita'), findsNothing);
    // Il menu non offre di eliminare, solo di riattivare.
    await tester.tap(find.byKey(const Key('menu-azioni')));
    await tester.pumpAndSettle();
    expect(find.text('Elimina'), findsNothing);
    await tester.tap(find.text('Riattiva').last);
    await tester.pumpAndSettle();
    expect(
      finte.dati.pazienti.firstWhere((p) => p.id == 'p4').stato,
      StatoPaziente.attivo,
    );
  });

  testWidgets('le azioni rapide portano alle schermate giuste', (tester) async {
    await avvia(tester);
    await apri(tester, 'Marco');
    await tester.tap(find.byKey(const Key('azione-obiettivi')));
    await tester.pumpAndSettle();
    expect(find.text('Salva obiettivi'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('azione-piano')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Salva e assegna'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('azione-peso')));
    await tester.pumpAndSettle();
    expect(find.text('Registra peso'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('azione-commenta')));
    await tester.pumpAndSettle();
    expect(find.text('Tocca un check-in per commentarlo.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('azione-visita')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scheda-checkIn')), findsNothing);
  });
}
