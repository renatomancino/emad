import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import '../../domain/repository/agenda_repository.dart';
import '../../domain/repository/pazienti_repository.dart';
import 'pazienti_repository_supabase.dart' show traduciErrore;

/// [AgendaRepository] su Supabase (tabelle `disponibilita`,
/// `finestre_prenotazione`, `visite`; migrazioni 001, 002 e 015). La RLS fa
/// vedere a ciascuno solo le proprie visite; il paziente prenota, sposta e
/// annulla solo con le RPC, che ricontrollano finestra, slot e termine. Gli
/// avvisi li crea il database con i trigger. Nei log va solo il codice
/// dell'errore, mai dati personali.
class AgendaRepositorySupabase extends AgendaRepository {
  AgendaRepositorySupabase(this._db);

  final SupabaseClient _db;

  static const _colonne = 'id, paziente_id, inizio, durata_min, stato, origine, nota';

  String? get _uid => _db.auth.currentUser?.id;

  Future<T> _chiama<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on ErroreOperazione {
      rethrow;
    } on PostgrestException catch (e) {
      debugPrint('Agenda: errore ${e.code}');
      if (e.code == '23P01') {
        // Due casi: slot già occupato (vincolo `visite_slot_unico`) oppure
        // paziente con già una visita futura (hint CN004 del trigger).
        if (e.hint == 'CN004' || e.message.contains('visita futura')) {
          throw const ErroreOperazione(
            'Il paziente ha già una visita futura: spostala o annullala prima '
            'di fissarne un\'altra.',
            codice: 'CN004',
          );
        }
        throw const ErroreOperazione(
          'Quell\'orario è già occupato da un\'altra visita.',
          codice: 'CN003',
        );
      }
      if (e.code == '42501') {
        throw const ErroreOperazione(
          'Operazione non consentita per questo paziente.',
          codice: 'CN007',
        );
      }
      throw traduciErrore(e);
    } catch (e) {
      throw traduciErrore(e);
    }
  }

  static DateTime _data(Object? v) => DateTime.parse(v as String).toLocal();

  static Visita _visita(Map<String, dynamic> r) => Visita(
    id: r['id'] as String,
    pazienteId: r['paziente_id'] as String,
    inizio: _data(r['inizio']),
    durataMin: (r['durata_min'] as num).toInt(),
    stato: StatoVisita.daDb(r['stato'] as String?),
    origine: OrigineVisita.daDb(r['origine'] as String?),
    nota: r['nota'] as String?,
  );

  /// "09:30:00" -> minuti dalla mezzanotte.
  static int _minuti(Object? v) {
    final p = (v as String).split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  static String _hhmm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  /// Mezzanotte di Roma del giorno di [d] (la mezzanotte esiste sempre).
  static DateTime _inizioGiorno(DateTime d) =>
      istanteRoma(d.year, d.month, d.day, 0, 0)!;

  static String _iso(DateTime d) => d.toUtc().toIso8601String();

  Future<DisponibilitaSettimanale> _leggiDisponibilita(
    String nutrizionistaId,
  ) async {
    final r = await Future.wait<Object?>([
      _db
          .from('disponibilita')
          .select('giorno_settimana, ora_inizio, ora_fine')
          .eq('nutrizionista_id', nutrizionistaId),
      _db
          .from('nutrizionisti')
          .select('durata_visita_min')
          .eq('id', nutrizionistaId)
          .maybeSingle(),
    ]);
    final fasce = r[0] as List;
    final nut = r[1] as Map<String, dynamic>?;
    return DisponibilitaSettimanale(
      durataMin:
          (nut?['durata_visita_min'] as num?)?.toInt() ??
          DisponibilitaSettimanale.durataVisitaPredefinita,
      fasce: [
        for (final f in fasce)
          FasciaOraria(
            giorno: (f['giorno_settimana'] as num).toInt(),
            inizioMin: _minuti(f['ora_inizio']),
            fineMin: _minuti(f['ora_fine']),
          ),
      ],
    );
  }

  /// Riga `pazienti` Attiva del paziente collegato: chi si è scollegato e
  /// ricollegato ne ha più d'una (le vecchie sono archiviate), quindi si
  /// filtra sempre sul collegamento attivo.
  Future<({String id, String nutrizionistaId})?> _mioCollegamento() async {
    final r = await _db
        .from('pazienti')
        .select('id, nutrizionista_id')
        .eq('utente_id', _uid ?? '')
        .eq('stato', 'attivo')
        .maybeSingle();
    if (r == null) return null;
    return (
      id: r['id'] as String,
      nutrizionistaId: r['nutrizionista_id'] as String,
    );
  }

  FinestraPrenotazione? _finestra(Map<String, dynamic>? r) => r == null
      ? null
      : FinestraPrenotazione.date(
          DateTime.parse(r['dal'] as String),
          DateTime.parse(r['al'] as String),
        );

  // --- Nutrizionista -----------------------------------------------------------

  @override
  Future<DisponibilitaSettimanale> disponibilita() =>
      _chiama(() => _leggiDisponibilita(_uid ?? ''));

  @override
  Future<void> salvaDisponibilita(DisponibilitaSettimanale d) =>
      _chiama(() async {
        await _db.rpc(
          'salva_disponibilita',
          params: {
            'p_durata': d.durataMin,
            'p_fasce': [
              for (final f in d.fasce)
                {
                  'giorno': f.giorno,
                  'inizio': _hhmm(f.inizioMin),
                  'fine': _hhmm(f.fineMin),
                },
            ],
          },
        );
        notifyListeners();
      });

  @override
  Future<List<Visita>> visite({
    required DateTime da,
    required DateTime a,
    String? pazienteId,
  }) => _chiama(() async {
    var q = _db
        .from('visite')
        .select(_colonne)
        .lt('inizio', _iso(_inizioGiorno(DateTime(a.year, a.month, a.day + 1))))
        .gt('fine', _iso(_inizioGiorno(da)));
    if (pazienteId != null) q = q.eq('paziente_id', pazienteId);
    final righe = await q.order('inizio');
    return [for (final r in righe) _visita(r)];
  });

  @override
  Future<List<Visita>> visitePaziente(String pazienteId) => _chiama(() async {
    final righe = await _db
        .from('visite')
        .select(_colonne)
        .eq('paziente_id', pazienteId)
        .order('inizio', ascending: false);
    return [for (final r in righe) _visita(r)];
  });

  @override
  Future<Visita> fissa({
    required String pazienteId,
    required DateTime inizio,
    int? durataMin,
    String? nota,
  }) => _chiama(() async {
    final durata =
        durataMin ?? (await _leggiDisponibilita(_uid ?? '')).durataMin;
    final riga = await _db
        .from('visite')
        .insert({
          'nutrizionista_id': _uid,
          'paziente_id': pazienteId,
          'inizio': _iso(inizio),
          'durata_min': durata,
          'stato': 'fissata',
          'origine': 'nutrizionista',
          if (nota != null && nota.trim().isNotEmpty) 'nota': nota.trim(),
        })
        .select(_colonne)
        .single();
    notifyListeners();
    return _visita(riga);
  });

  @override
  Future<void> sposta(String visitaId, DateTime nuovoInizio) =>
      _chiama(() async {
        // Il trigger riporta a Fissata una visita Prenotata spostata (SCD_2).
        await _db
            .from('visite')
            .update({'inizio': _iso(nuovoInizio)})
            .eq('id', visitaId);
        notifyListeners();
      });

  @override
  Future<void> annulla(String visitaId) => _chiama(() async {
    await _db
        .from('visite')
        .update({
          'stato': 'annullata',
          'annullata_il': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', visitaId);
    notifyListeners();
  });

  @override
  Future<void> segnaSvolta(String visitaId) => _chiama(() async {
    await _db.from('visite').update({'stato': 'svolta'}).eq('id', visitaId);
    notifyListeners();
  });

  @override
  Future<FinestraPrenotazione?> finestra(String pazienteId) =>
      _chiama(() async {
        final r = await _db
            .from('finestre_prenotazione')
            .select('dal, al')
            .eq('paziente_id', pazienteId)
            .maybeSingle();
        return _finestra(r);
      });

  @override
  Future<void> salvaFinestra(String pazienteId, FinestraPrenotazione f) =>
      _chiama(() async {
        String d(DateTime x) =>
            '${x.year.toString().padLeft(4, '0')}-'
            '${x.month.toString().padLeft(2, '0')}-'
            '${x.day.toString().padLeft(2, '0')}';
        await _db.from('finestre_prenotazione').upsert({
          'paziente_id': pazienteId,
          'dal': d(f.dal),
          'al': d(f.al),
        });
        notifyListeners();
      });

  @override
  Future<int> segnaVisiteSvolte() => _chiama(() async {
    final n = await _db.rpc('segna_visite_svolte');
    final tante = (n as num?)?.toInt() ?? 0;
    if (tante > 0) notifyListeners();
    return tante;
  });

  // --- Paziente ---------------------------------------------------------------------

  @override
  Future<DisponibilitaSettimanale> disponibilitaDelMioNutrizionista() =>
      _chiama(() async {
        final c = await _mioCollegamento();
        if (c == null) return const DisponibilitaSettimanale();
        return _leggiDisponibilita(c.nutrizionistaId);
      });

  @override
  Future<List<Visita>> mieVisite() => _chiama(() async {
    final c = await _mioCollegamento();
    if (c == null) return const <Visita>[];
    final righe = await _db
        .from('visite')
        .select(_colonne)
        .eq('paziente_id', c.id)
        .order('inizio', ascending: false);
    return [for (final r in righe) _visita(r)];
  });

  @override
  Future<FinestraPrenotazione?> miaFinestra() => _chiama(() async {
    final c = await _mioCollegamento();
    if (c == null) return null;
    final r = await _db
        .from('finestre_prenotazione')
        .select('dal, al')
        .eq('paziente_id', c.id)
        .maybeSingle();
    return _finestra(r);
  });

  @override
  Future<List<Intervallo>> intervalliOccupati({
    required DateTime da,
    required DateTime a,
  }) => _chiama(() async {
    final righe = await _db.rpc(
      'intervalli_occupati',
      params: {
        'p_da': _iso(_inizioGiorno(da)),
        'p_a': _iso(_inizioGiorno(DateTime(a.year, a.month, a.day + 1))),
      },
    );
    return [
      for (final r in righe as List)
        Intervallo(_data(r['inizio']), _data(r['fine'])),
    ];
  });

  @override
  Future<Visita> prenota(DateTime inizio) => _chiama(() async {
    final id = await _db.rpc('prenota_visita', params: {'p_inizio': _iso(inizio)});
    final riga = await _db.from('visite').select(_colonne).eq('id', id as String).single();
    notifyListeners();
    return _visita(riga);
  });

  @override
  Future<void> annullaMia(String visitaId) => _chiama(() async {
    await _db.rpc('annulla_visita', params: {'p_visita': visitaId});
    notifyListeners();
  });

  @override
  Future<void> spostaMia(String visitaId, DateTime nuovoInizio) =>
      _chiama(() async {
        await _db.rpc(
          'sposta_visita',
          params: {'p_visita': visitaId, 'p_nuovo_inizio': _iso(nuovoInizio)},
        );
        notifyListeners();
      });

  @override
  Future<int> avvisiFinestra() => _chiama(() async {
    final n = await _db.rpc('genera_avvisi_finestra');
    return (n as num?)?.toInt() ?? 0;
  });
}
