import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:cenato/data/supabase/check_in_repository_supabase.dart';
import 'package:cenato/data/supabase/misure_repository_supabase.dart';
import 'package:cenato/domain/modelli/check_in.dart';
import 'package:cenato/domain/repository/pazienti_repository.dart'
    show ErroreOperazione;

/// Repository Supabase dei check-in e del peso contro un server HTTP finto
/// (come i test di ModelliRepositorySupabase): si controllano le richieste
/// inviate a PostgREST e la lettura degli errori. UC_GD_1, RF_GD_3, RF_GM_1;
/// decisioni D44 e D50.

void main() {
  late List<http.Request> richieste;

  SupabaseClient client(http.Response Function(http.Request) f) {
    richieste = [];
    return SupabaseClient(
      'https://prova.supabase.co',
      'chiave-anon',
      httpClient: MockClient((r) async {
        richieste.add(r);
        final ris = f(r);
        return http.Response.bytes(
          ris.bodyBytes,
          ris.statusCode,
          headers: ris.headers,
          request: r,
        );
      }),
    );
  }

  http.Response json(Object corpo, [int stato = 200]) => http.Response(
    jsonEncode(corpo),
    stato,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  http.Response errore(String codice, [int stato = 409]) => json({
    'code': codice,
    'message': 'errore $codice',
    'details': null,
    'hint': null,
  }, stato);

  Map<String, dynamic> rigaCheckIn(String stato, {String? alternativa}) => {
    'id': 'ci-1',
    'pasto_id': 'pasto-1',
    'data': '2026-11-23',
    'stato': stato,
    'alternativa_id': alternativa,
    'etichetta': null,
    'nota': null,
    'aggiornato_il': '2026-11-23T12:00:00+00:00',
  };

  final seguito = CheckIn(
    pastoId: 'pasto-1',
    data: DateTime(2026, 11, 23, 15),
    stato: StatoCheckIn.seguito,
  );

  group('CheckInRepositorySupabase.registra', () {
    test('primo check-in: INSERT con paziente, pasto e data', () async {
      final r = CheckInRepositorySupabase(
        client((_) => json(rigaCheckIn('seguito'), 201)),
      );
      final salvato = await r.registra('paz-1', seguito);
      expect(richieste.single.method, 'POST');
      expect(richieste.single.url.path, '/rest/v1/check_in');
      final corpo = jsonDecode(richieste.single.body) as Map<String, dynamic>;
      expect(corpo['paziente_id'], 'paz-1');
      expect(corpo['pasto_id'], 'pasto-1');
      expect(corpo['data'], '2026-11-23');
      expect(corpo['stato'], 'seguito');
      expect(salvato.id, 'ci-1');
      expect(salvato.stato, StatoCheckIn.seguito);
    });

    test('correzione: 23505 → UPDATE delle sole quattro colonne', () async {
      final r = CheckInRepositorySupabase(
        client(
          (req) => req.method == 'POST'
              ? errore('23505')
              : json([rigaCheckIn('saltato')]),
        ),
      );
      final salvato = await r.registra(
        'paz-1',
        CheckIn(
          pastoId: 'pasto-1',
          data: DateTime(2026, 11, 23),
          stato: StatoCheckIn.saltato,
        ),
      );
      expect(richieste.map((q) => q.method), ['POST', 'PATCH']);
      final patch = richieste.last;
      final corpo = jsonDecode(patch.body) as Map<String, dynamic>;
      // Solo le colonne concesse in UPDATE, con i null espliciti.
      expect(corpo.keys.toSet(), {
        'stato',
        'alternativa_id',
        'etichetta',
        'nota',
      });
      expect(corpo['alternativa_id'], isNull);
      expect(patch.url.queryParameters['paziente_id'], 'eq.paz-1');
      expect(patch.url.queryParameters['pasto_id'], 'eq.pasto-1');
      expect(patch.url.queryParameters['data'], 'eq.2026-11-23');
      expect(salvato.stato, StatoCheckIn.saltato);
    });

    test('UPDATE senza righe (RLS): correzione oltre il termine', () async {
      final r = CheckInRepositorySupabase(
        client((req) => req.method == 'POST' ? errore('23505') : json([])),
      );
      expect(
        () => r.registra('paz-1', seguito),
        throwsA(
          isA<ErroreOperazione>().having(
            (e) => e.codice,
            'codice',
            'correzione_scaduta',
          ),
        ),
      );
    });

    test('INSERT rifiutato dalla policy (42501): oltre il termine', () async {
      final r = CheckInRepositorySupabase(client((_) => errore('42501', 403)));
      expect(
        () => r.registra('paz-1', seguito),
        throwsA(
          isA<ErroreOperazione>().having(
            (e) => e.codice,
            'codice',
            'correzione_scaduta',
          ),
        ),
      );
    });

    test('rete assente: errore "rete", nessun avviso ai listener', () async {
      final db = SupabaseClient(
        'https://prova.supabase.co',
        'chiave-anon',
        httpClient: MockClient((_) async => throw http.ClientException('no')),
      );
      final r = CheckInRepositorySupabase(db);
      var avvisi = 0;
      r.addListener(() => avvisi++);
      await expectLater(
        r.registra('paz-1', seguito),
        throwsA(
          isA<ErroreOperazione>().having((e) => e.codice, 'codice', 'rete'),
        ),
      );
      expect(avvisi, 0);
    });
  });

  group('MisureRepositorySupabase.registraPeso', () {
    Map<String, dynamic> rigaPeso(double kg) => {
      'id': 'mp-1',
      'data': '2026-11-23',
      'valore_kg': kg,
      'inserita_da': 'paz-utente',
    };

    test('INSERT con chi inserisce la misura', () async {
      final r = MisureRepositorySupabase(
        client((_) => json(rigaPeso(72.5), 201)),
        idUtente: () => 'paz-utente',
      );
      final m = await r.registraPeso(
        'paz-1',
        data: DateTime(2026, 11, 23),
        valoreKg: 72.5,
      );
      final corpo = jsonDecode(richieste.single.body) as Map<String, dynamic>;
      expect(corpo['inserita_da'], 'paz-utente');
      expect(corpo['valore_kg'], 72.5);
      expect(m.valoreKg, 72.5);
    });

    test(
      'stesso giorno senza conferma: peso_esistente, niente UPDATE',
      () async {
        final r = MisureRepositorySupabase(
          client((_) => errore('23505')),
          idUtente: () => 'paz-utente',
        );
        await expectLater(
          r.registraPeso('paz-1', data: DateTime(2026, 11, 23), valoreKg: 72),
          throwsA(
            isA<ErroreOperazione>().having(
              (e) => e.codice,
              'codice',
              'peso_esistente',
            ),
          ),
        );
        expect(richieste, hasLength(1));
      },
    );

    test(
      'sostituzione: UPDATE di valore_kg; senza righe è peso_altrui',
      () async {
        final ok = MisureRepositorySupabase(
          client(
            (req) =>
                req.method == 'POST' ? errore('23505') : json([rigaPeso(71.8)]),
          ),
          idUtente: () => 'paz-utente',
        );
        final m = await ok.registraPeso(
          'paz-1',
          data: DateTime(2026, 11, 23),
          valoreKg: 71.8,
          sostituisci: true,
        );
        expect((jsonDecode(richieste.last.body) as Map).keys.toSet(), {
          'valore_kg',
        });
        expect(m.valoreKg, 71.8);

        final altrui = MisureRepositorySupabase(
          client((req) => req.method == 'POST' ? errore('23505') : json([])),
          idUtente: () => 'paz-utente',
        );
        expect(
          () => altrui.registraPeso(
            'paz-1',
            data: DateTime(2026, 11, 23),
            valoreKg: 71.8,
            sostituisci: true,
          ),
          throwsA(
            isA<ErroreOperazione>().having((e) => e.codice, 'c', 'peso_altrui'),
          ),
        );
      },
    );
  });
}
