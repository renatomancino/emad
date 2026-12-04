import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cenato/data/finto/dashboard_finta.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/data/finto/pazienti_repository_finto.dart';
import 'package:cenato/data/supabase/pazienti_repository_supabase.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/modelli/dashboard.dart';
import 'package:cenato/domain/modelli/paziente.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/regole/aderenza.dart';
import 'package:cenato/domain/regole/soglie.dart';
import 'package:cenato/main.dart';

/// Scheda "[RM] Calcolo aderenza, semaforo e dashboard del nutrizionista"
/// (UC_GAD_1, SC_GAD_1, RF_GAD_1, RF_GAD_2, RF_GI_6, RNF_P_2).
void main() {
  final oggi = DateTime(2026, 12, 4);
  CheckIn ci(String pasto, StatoCheckIn s) =>
      CheckIn(pastoId: pasto, data: oggi, stato: s);

  group('aderenzaGiorno', () {
    const previsti = ['c', 's', 'p', 'n'];
    test(
      'media dei punti: Seguito 1, Alternativa 1, Fuori piano 0,5, Saltato 0',
      () {
        expect(
          aderenzaGiorno(previsti, [
            ci('c', StatoCheckIn.seguito),
            ci('s', StatoCheckIn.alternativa),
            ci('p', StatoCheckIn.fuoriPiano),
            ci('n', StatoCheckIn.saltato),
          ]),
          closeTo(2.5 / 4, 1e-9),
        );
      },
    );
    test('pasto non registrato = 0', () {
      expect(aderenzaGiorno(previsti, [ci('c', StatoCheckIn.seguito)]), 0.25);
      expect(aderenzaGiorno(previsti, const []), 0);
    });
    test('i check-in di pasti non previsti (o extra) non contano', () {
      expect(
        aderenzaGiorno(previsti, [
          for (final p in previsti) ci(p, StatoCheckIn.seguito),
          ci('extra', StatoCheckIn.saltato),
        ]),
        1,
      );
    });
    test('giorno senza pasti previsti: nessun indice', () {
      expect(aderenzaGiorno(const [], [ci('c', StatoCheckIn.seguito)]), isNull);
    });
  });

  group('media a 3 giorni e soglie', () {
    test('media dei 3 giorni', () {
      expect(aderenzaMedia3Giorni([1, 0.5, 0.6]), closeTo(0.7, 1e-9));
    });
    test('conta solo i primi $giorniSemaforo giorni', () {
      expect(aderenzaMedia3Giorni([1, 1, 1, 0, 0]), 1);
    });
    test('meno di 3 giorni di dati: media dei giorni disponibili', () {
      expect(aderenzaMedia3Giorni([0.9, null, null]), 0.9);
      expect(aderenzaMedia3Giorni([0.6]), 0.6);
    });
    test('nessun dato', () {
      expect(aderenzaMedia3Giorni([null, null, null]), isNull);
      expect(aderenzaMedia3Giorni(const []), isNull);
      expect(semaforo(null), Semaforo.nessunDato);
    });
    test('bordi delle soglie: 0,8 è verde, 0,4 è giallo', () {
      expect(sogliaVerde, 0.8);
      expect(sogliaGiallo, 0.4);
      expect(semaforo(1), Semaforo.verde);
      expect(semaforo(0.8), Semaforo.verde);
      expect(semaforo(0.7999), Semaforo.giallo);
      expect(semaforo(0.4), Semaforo.giallo);
      expect(semaforo(0.3999), Semaforo.rosso);
      expect(semaforo(0), Semaforo.rosso);
    });
    test('0,8 calcolato da punti (niente errori di arrotondamento)', () {
      // 3 giorni da 4 pasti: 1 + 0,75 + 0,65... -> uso valori esatti.
      expect(semaforo(aderenzaMedia3Giorni([1, 0.75, 0.65])), Semaforo.verde);
      expect(
        semaforo(aderenzaMedia3Giorni([0.5, 0.25, 0.45])),
        Semaforo.giallo,
      );
    });
  });

  group('semaforoPaziente', () {
    test('senza piano: nessun dato', () {
      expect(
        semaforoPaziente(
          indici: const [],
          ultimoCheckIn: null,
          inizioPiano: null,
          oggi: oggi,
        ),
        Semaforo.nessunDato,
      );
    });
    test('mai un check-in: grigio nei primi giorni, poi rosso', () {
      Semaforo s(int giorniFa) => semaforoPaziente(
        indici: [0, 0, 0],
        ultimoCheckIn: null,
        inizioPiano: oggi.subtract(Duration(days: giorniFa)),
        oggi: oggi,
      );
      expect(s(giorniAttesaPrimoCheckIn - 1), Semaforo.nessunDato);
      expect(s(giorniAttesaPrimoCheckIn), Semaforo.rosso);
    });
    test('niente check-in negli ultimi 3 giorni: rosso (pasti a 0)', () {
      expect(
        semaforoPaziente(
          indici: [0, 0, 0],
          ultimoCheckIn: oggi.subtract(const Duration(days: 6)),
          inizioPiano: oggi.subtract(const Duration(days: 30)),
          oggi: oggi,
        ),
        Semaforo.rosso,
      );
    });
  });

  group('ordine della dashboard', () {
    RigaDashboard riga(String nome, double? indice, {StatoPaziente? stato}) =>
        RigaDashboard(
          id: nome,
          nome: nome,
          stato: stato ?? StatoPaziente.attivo,
          inizioPiano: indice == null ? null : DateTime(2026, 11, 1),
          ultimoCheckIn: DateTime(2026, 12, 3),
          giorni: [
            if (indice != null)
              GiornoSemaforo(
                data: DateTime(2026, 12, 3),
                pastiPrevisti: const ['a', 'b'],
                checkIn: [
                  if (indice >= 0.5)
                    CheckIn(
                      pastoId: 'a',
                      data: DateTime(2026, 12, 3),
                      stato: StatoCheckIn.seguito,
                    ),
                  if (indice >= 1)
                    CheckIn(
                      pastoId: 'b',
                      data: DateTime(2026, 12, 3),
                      stato: StatoCheckIn.seguito,
                    ),
                ],
              ),
          ],
        );
    test(
      'rossi, gialli, senza dati, verdi, poi archiviati; a parità per nome',
      () {
        final ordinate = ordinaDashboard([
          riga('Zeno', 1),
          riga('Anna', 1),
          riga('Luca', 1, stato: StatoPaziente.archiviato),
          riga('Bruno', null),
          riga('Sara', 0.5),
          riga('Paolo', 0),
        ], oggi);
        expect(ordinate.map((r) => r.nome), [
          'Paolo',
          'Sara',
          'Bruno',
          'Anna',
          'Zeno',
          'Luca',
        ]);
      },
    );
  });

  test('riga di dashboard_pazienti letta dal JSON', () {
    final r = rigaDashboardDaJson({
      'id': 'x',
      'nome': 'Marco Esposito',
      'stato': 'attivo',
      'archiviato_da': null,
      'data_collegamento': '2026-10-20T10:00:00+00:00',
      'inizio_piano': '2026-10-21',
      'giorni': [
        {
          'data': '2026-12-03',
          'previsti': ['a', 'b', 'c', 'd'],
          'check_in': [
            {'pasto_id': 'a', 'stato': 'seguito'},
            {'pasto_id': 'b', 'stato': 'fuori_piano'},
          ],
        },
      ],
      'ultimo_check_in': '2026-12-03',
      'prossima_visita': '2026-12-11T08:45:00+00:00',
      'ultima_visita': null,
    });
    expect(r.nome, 'Marco Esposito');
    expect(r.inizioPiano, DateTime(2026, 10, 21));
    expect(r.ultimoCheckIn, DateTime(2026, 12, 3));
    expect(r.giorni.single.indice, 1.5 / 4);
    expect(r.semaforoAl(oggi), Semaforo.rosso);
    expect(r.prossimaVisita, isNotNull);
    expect(r.ultimaVisita, isNull);
  });

  group('schermata Pazienti (dashboard)', () {
    Future<DipendenzeFinte> avvia(WidgetTester tester, {int extra = 0}) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      await DashboardFinta.carica(finte);
      for (var i = 0; i < extra; i++) {
        finte.dati.pazienti.add(
          PazienteElenco(
            id: 'n$i',
            nome: 'Prova $i',
            stato: StatoPaziente.attivo,
          ),
        );
      }
      await tester.pumpWidget(CenatoApp(dip: finte.dip));
      await tester.pumpAndSettle();
      return finte;
    }

    testWidgets('verde, giallo, rosso e nessun dato, rossi prima', (
      tester,
    ) async {
      final finte = await avvia(tester);
      expect(find.byKey(const Key('semaforo-rosso')), findsOneWidget);
      expect(find.byKey(const Key('semaforo-giallo')), findsOneWidget);
      expect(find.byKey(const Key('semaforo-verde')), findsOneWidget);
      expect(find.byKey(const Key('semaforo-nessunDato')), findsOneWidget);
      double y(String id) =>
          tester.getTopLeft(find.byKey(Key('paziente-$id'))).dy;
      // Paolo (rosso) < Sara (giallo) < Chiara (nessun dato) < Marco (verde)
      expect(y('p3'), lessThan(y('p2')));
      expect(y('p2'), lessThan(y('p5')));
      expect(y('p5'), lessThan(y('p1')));
      // Archiviati fuori dal filtro di default.
      expect(find.text('Luca'), findsNothing);
      // Una sola richiesta per tutti i pazienti (RNF_P_2).
      expect(finte.pazienti.chiamateDashboard, 1);
      expect(
        find.text(
          'Il semaforo indica dove serve attenzione, non è una misura clinica.',
        ),
        findsOneWidget,
      );
      // Paolo è fermo da 4 giorni (avviso di inattività, RF_GN_3).
      expect(find.textContaining('Ultimo check-in: ieri'), findsNWidgets(2));
      expect(
        find.textContaining('Ultimo check-in: 4 giorni fa'),
        findsOneWidget,
      );
      expect(find.textContaining('Visita: '), findsNWidgets(2));
    });

    testWidgets('archiviati senza semaforo; ricerca per nome', (tester) async {
      await avvia(tester);
      await tester.tap(find.text('Tutti'));
      await tester.pumpAndSettle();
      expect(find.text('Luca'), findsOneWidget);
      expect(find.text('Archiviato'), findsWidgets);
      await tester.enterText(find.byType(TextField), 'sar');
      await tester.pumpAndSettle();
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Marco'), findsNothing);
    });

    testWidgets('spiegazione del semaforo con le soglie', (tester) async {
      await avvia(tester);
      await tester.tap(find.byKey(const Key('spiegazione-semaforo')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Verde: da 80%'), findsOneWidget);
      expect(find.textContaining('Rosso: sotto 40%'), findsOneWidget);
    });

    testWidgets('30 pazienti in una richiesta', (tester) async {
      final finte = await avvia(tester, extra: 26);
      expect(finte.dati.pazienti.length, 31);
      expect(finte.pazienti.chiamateDashboard, 1);
      expect(find.byKey(const Key('semaforo-nessunDato')), findsWidgets);
    });

    testWidgets('errore di rete: Riprova', (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final finte = DipendenzeFinte(ruolo: Ruolo.nutrizionista);
      finte.piani.nonRaggiungibile = true;
      await tester.pumpWidget(CenatoApp(dip: finte.dip));
      await tester.pumpAndSettle();
      expect(find.text('Riprova'), findsOneWidget);
      finte.piani.nonRaggiungibile = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.text('Marco'), findsOneWidget);
    });
  });

  test('DatiFinti non cambia con la dashboard', () {
    expect(DatiFinti().pazienti.length, 4);
  });
}
