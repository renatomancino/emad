import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/modelli/storico.dart';
import '../../domain/regole/commenti.dart';
import '../../domain/repository/commenti_repository.dart';
import '../../domain/repository/pazienti_repository.dart';
import 'pazienti_repository_supabase.dart' show traduciErrore;

/// [CommentiRepository] su Supabase (tabella `commenti`, migrazione 012).
/// La RLS lascia scrivere solo il nutrizionista che segue il paziente, con
/// paziente attivo, e modificare solo i propri commenti entro 15 minuti; la
/// notifica al paziente la crea un trigger del database. Nei log va solo il
/// codice dell'errore, mai il testo.
class CommentiRepositorySupabase extends CommentiRepository {
  CommentiRepositorySupabase(this._db);

  final SupabaseClient _db;

  static const _colonne = 'id, testo, creato_il';

  Future<T> _chiama<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on ErroreOperazione {
      rethrow;
    } on PostgrestException catch (e) {
      debugPrint('Commento non salvato: ${e.code}');
      if (e.code == '42501') {
        throw const ErroreOperazione(
          'Non puoi commentare questo paziente: deve essere tra i tuoi '
          'pazienti attivi.',
          codice: 'permesso',
        );
      }
      if (e.code == '23514') {
        throw const ErroreOperazione(
          'Il commento deve avere tra 1 e $lunghezzaMassimaCommento caratteri.',
          codice: 'testo',
        );
      }
      throw traduciErrore(e);
    } catch (e) {
      throw traduciErrore(e);
    }
  }

  static CommentoCheckIn _daRiga(Map<String, dynamic> r) => CommentoCheckIn(
    id: r['id'] as String,
    testo: r['testo'] as String,
    creatoIl: DateTime.parse(r['creato_il'] as String).toLocal(),
  );

  void _valida(String testo) {
    final errore = validaCommento(testo);
    if (errore != null) throw ErroreOperazione(errore, codice: 'testo');
  }

  @override
  Future<CommentoCheckIn> crea(String checkInId, String testo) =>
      _chiama(() async {
        _valida(testo);
        final riga = await _db
            .from('commenti')
            .insert({
              'check_in_id': checkInId,
              'nutrizionista_id': _db.auth.currentUser?.id,
              'testo': testo.trim(),
            })
            .select(_colonne)
            .single();
        notifyListeners();
        return _daRiga(riga);
      });

  @override
  Future<CommentoCheckIn> modifica(String commentoId, String testo) =>
      _chiama(() async {
        _valida(testo);
        // Oltre i 15 minuti la RLS non trova la riga: nessuna riga = scaduta.
        final righe = await _db
            .from('commenti')
            .update({'testo': testo.trim()})
            .eq('id', commentoId)
            .select(_colonne);
        if (righe.isEmpty) {
          throw const ErroreOperazione(
            'Sono passati più di $minutiModificaCommento minuti: il commento '
            'non si può più modificare.',
            codice: 'modifica_scaduta',
          );
        }
        notifyListeners();
        return _daRiga(righe.first);
      });

  @override
  Future<int> nonLetti(String pazienteId) => _chiama(() async {
    final r = await _db
        .from('commenti')
        .select('id, check_in!inner(paziente_id)')
        .eq('check_in.paziente_id', pazienteId)
        .isFilter('letto_il', null)
        .count(CountOption.exact);
    return r.count;
  });

  /// RPC `segna_commenti_letti` (migrazione 013): il paziente cambia solo
  /// `letto_il` dei commenti ai propri check-in.
  @override
  Future<int> segnaLetti(String pazienteId) => _chiama(() async {
    final n = await _db.rpc(
      'segna_commenti_letti',
      params: {'p_paziente_id': pazienteId},
    );
    final letti = (n as num?)?.toInt() ?? 0;
    if (letti > 0) notifyListeners();
    return letti;
  });
}
