import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Disponibilità aperta dal calendario (UC_GV_4), con il router vero: alla
/// chiusura si torna al calendario e la pagina non riappare.
void main() {
  Future<void> apri(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
    await tester.pumpWidget(CenatoApp(dip: finte.dip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendario').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Imposta la disponibilità'));
    await tester.pumpAndSettle();
    expect(find.text('Quando ricevi?'), findsOneWidget);
  }

  testWidgets('Indietro riporta al calendario', (tester) async {
    await apri(tester);
    await tester.tap(find.text('Indietro'));
    await tester.pumpAndSettle();
    expect(find.text('Quando ricevi?'), findsNothing);
    expect(find.text('Imposta la disponibilità'), findsOneWidget);
  });

  testWidgets('Salva riporta al calendario', (tester) async {
    await apri(tester);
    await tester.tap(find.text('Aggiungi fascia').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva disponibilità'));
    await tester.pumpAndSettle();
    expect(find.text('Quando ricevi?'), findsNothing);
    expect(find.text('Fissa visita'), findsOneWidget);
  });
}
