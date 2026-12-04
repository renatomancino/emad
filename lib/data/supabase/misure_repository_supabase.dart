import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/modelli/misura_peso.dart';
import '../../domain/repository/misure_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import 'check_in_repository_supabase.dart' show dataDb;
import 'pazienti_repository_supabase.dart' show traduciErrore;

const _colonne = 'id, data, valore_kg, inserita_da';

/// [MisureRepository] sulla tabella `misure_peso` (001, 002). Il paziente
/// scrive i propri pesi, il nutrizionista quelli dei propri pazienti
/// (`misure_peso_insert`). La UPDATE è permessa solo a chi ha inserito la
/// misura e solo su `valore_kg`: una sostituzione che la RLS blocca non
/// aggiorna righe e diventa l'errore `peso_altrui`.
class MisureRepositorySupabase extends MisureRepository {
  MisureRepositorySupabase(this._db, {String? Function()? idUtente})
    : _idUtente = idUtente ?? (() => _db.auth.currentUser?.id);

  final SupabaseClient _db;

  /// Utente collegato (chi inserisce la misura); i test lo passano.
  final String? Function() _idUtente;

  Future<T> _chiama<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      if (e is ErroreOperazione) rethrow;
      throw traduciErrore(e);
    }
  }

  @override
  Future<List<MisuraPeso>> pesi(String pazienteId) => _chiama(() async {
    final righe = await _db
        .from('misure_peso')
        .select(_colonne)
        .eq('paziente_id', pazienteId)
        .order('data');
    return [for (final r in righe) _daRiga(r)];
  });

  @override
  Future<MisuraPeso> registraPeso(
    String pazienteId, {
    required DateTime data,
    required double valoreKg,
    bool sostituisci = false,
  }) => _chiama(() async {
    final utente = _idUtente();
    if (utente == null) {
      throw const ErroreOperazione('Sessione scaduta: accedi di nuovo.');
    }
    try {
      final riga = await _db
          .from('misure_peso')
          .insert({
            'paziente_id': pazienteId,
            'data': dataDb(data),
            'valore_kg': valoreKg,
            'inserita_da': utente,
          })
          .select(_colonne)
          .single();
      notifyListeners();
      return _daRiga(riga);
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
      // Esiste già un peso quel giorno (unique paziente+data).
      if (!sostituisci) {
        throw const ErroreOperazione(
          'C\'è già un peso per questo giorno.',
          codice: 'peso_esistente',
        );
      }
      final aggiornate = await _db
          .from('misure_peso')
          .update({'valore_kg': valoreKg})
          .eq('paziente_id', pazienteId)
          .eq('data', dataDb(data))
          .select(_colonne);
      if (aggiornate.isEmpty) {
        throw const ErroreOperazione(
          'Il peso di questo giorno l\'ha inserito un\'altra persona: non '
          'puoi sostituirlo.',
          codice: 'peso_altrui',
        );
      }
      notifyListeners();
      return _daRiga(aggiornate.first);
    }
  });

  static MisuraPeso _daRiga(Map<String, dynamic> r) => MisuraPeso(
    id: r['id'] as String,
    data: DateTime.parse(r['data'] as String),
    valoreKg: (r['valore_kg'] as num).toDouble(),
    inseritaDa: r['inserita_da'] as String?,
  );
}
