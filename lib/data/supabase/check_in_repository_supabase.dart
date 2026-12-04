import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/modelli/piano_alimentare.dart' show TipoPasto;
import '../../domain/regole/check_in.dart';
import '../../domain/repository/check_in_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import 'pazienti_repository_supabase.dart' show traduciErrore;

const _colonne =
    'id, pasto_id, data, stato, alternativa_id, etichetta, nota, aggiornato_il';

const _colonneExtra = 'id, data, tipo, etichetta, nota, creato_il';

/// "2026-12-04": formato delle colonne `date`.
String dataDb(DateTime d) {
  final g = soloData(d);
  return '${g.year.toString().padLeft(4, '0')}-'
      '${g.month.toString().padLeft(2, '0')}-'
      '${g.day.toString().padLeft(2, '0')}';
}

/// [CheckInRepository] sulla tabella `check_in` (migrazioni 001 e 002).
///
/// Niente upsert di PostgREST: la UPDATE è concessa solo sulle colonne
/// `stato, alternativa_id, etichetta, nota`, mentre un upsert riscrive tutte
/// le colonne inviate e verrebbe rifiutato. Quindi: INSERT; se la riga
/// esiste già (23505, vincolo unique paziente+pasto+data) UPDATE delle sole
/// quattro colonne. Una UPDATE bloccata dalla RLS non dà errore ma nessuna
/// riga: vuol dire correzione oltre il termine (UC_GD_1, flusso 3.11).
class CheckInRepositorySupabase extends CheckInRepository {
  CheckInRepositorySupabase(this._db);

  final SupabaseClient _db;

  Future<T> _chiama<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      if (e is ErroreOperazione) rethrow;
      // 42501: la policy di INSERT ha rifiutato la riga (data fuori dalla
      // finestra o collegamento non più attivo).
      if (e is PostgrestException && e.code == '42501') {
        throw const ErroreOperazione(
          messaggioCorrezioneScaduta,
          codice: 'correzione_scaduta',
        );
      }
      throw traduciErrore(e);
    }
  }

  @override
  Future<List<CheckIn>> delGiorno(String pazienteId, DateTime data) =>
      _chiama(() async {
        final righe = await _db
            .from('check_in')
            .select(_colonne)
            .eq('paziente_id', pazienteId)
            .eq('data', dataDb(data));
        return [for (final r in righe) daRiga(r)];
      });

  @override
  Future<CheckIn> registra(String pazienteId, CheckIn checkIn) =>
      _chiama(() async {
        final problema = validaCheckIn(checkIn);
        if (problema != null) {
          throw ErroreOperazione(problema, codice: 'non_valido');
        }
        // Le colonne che non valgono per lo stato vanno inviate come null:
        // i vincoli CHECK le rifiutano altrimenti (passando da Alternativa a
        // Seguito l'alternativa va tolta).
        final scelta = <String, dynamic>{
          'stato': checkIn.stato.valoreDb,
          'alternativa_id': checkIn.alternativaId,
          'etichetta': checkIn.etichetta,
          'nota': checkIn.nota,
        };
        Map<String, dynamic> riga;
        try {
          riga = await _db
              .from('check_in')
              .insert({
                'paziente_id': pazienteId,
                'pasto_id': checkIn.pastoId,
                'data': dataDb(checkIn.data),
                ...scelta,
              })
              .select(_colonne)
              .single();
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow;
          // Esiste già: è una correzione.
          final aggiornate = await _db
              .from('check_in')
              .update(scelta)
              .eq('paziente_id', pazienteId)
              .eq('pasto_id', checkIn.pastoId)
              .eq('data', dataDb(checkIn.data))
              .select(_colonne);
          if (aggiornate.isEmpty) {
            throw const ErroreOperazione(
              messaggioCorrezioneScaduta,
              codice: 'correzione_scaduta',
            );
          }
          riga = aggiornate.first;
        }
        notifyListeners();
        return daRiga(riga);
      });

  @override
  Future<List<PastoExtra>> extraDelGiorno(String pazienteId, DateTime data) =>
      _chiama(() async {
        final righe = await _db
            .from('pasti_extra')
            .select(_colonneExtra)
            .eq('paziente_id', pazienteId)
            .eq('data', dataDb(data))
            .order('creato_il');
        return [for (final r in righe) extraDaRiga(r)];
      });

  @override
  Future<PastoExtra> registraExtra(String pazienteId, PastoExtra extra) =>
      _chiama(() async {
        final problema = validaPastoExtra(
          etichetta: extra.etichetta,
          nota: extra.nota,
        );
        if (problema != null) {
          throw ErroreOperazione(problema, codice: 'non_valido');
        }
        // La colonna `tipo` arriva con la migrazione 010.
        final riga = await _db
            .from('pasti_extra')
            .insert({
              'paziente_id': pazienteId,
              'data': dataDb(extra.data),
              'tipo': extra.tipo?.valoreDb,
              'etichetta': extra.etichetta,
              'nota': extra.nota,
            })
            .select(_colonneExtra)
            .single();
        notifyListeners();
        return extraDaRiga(riga);
      });

  /// Una riga di `pasti_extra` come [PastoExtra].
  static PastoExtra extraDaRiga(Map<String, dynamic> r) => PastoExtra(
    id: r['id'] as String,
    data: DateTime.parse(r['data'] as String),
    tipo: r['tipo'] == null ? null : TipoPasto.daDb(r['tipo'] as String),
    etichetta: r['etichetta'] as String?,
    nota: r['nota'] as String?,
    creatoIl: DateTime.tryParse((r['creato_il'] as String?) ?? ''),
  );

  /// Una riga di `check_in` come [CheckIn].
  static CheckIn daRiga(Map<String, dynamic> r) => CheckIn(
    id: r['id'] as String,
    pastoId: r['pasto_id'] as String,
    data: DateTime.parse(r['data'] as String),
    stato: StatoCheckIn.daDb(r['stato'] as String?),
    alternativaId: r['alternativa_id'] as String?,
    etichetta: r['etichetta'] as String?,
    nota: r['nota'] as String?,
    aggiornatoIl: DateTime.tryParse((r['aggiornato_il'] as String?) ?? ''),
  );
}
