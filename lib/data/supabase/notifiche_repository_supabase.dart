import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/modelli/notifica.dart';
import '../../domain/repository/notifiche_repository.dart';
import 'pazienti_repository_supabase.dart' show traduciErrore;

/// [NotificheRepository] su Supabase (tabelle `notifiche`,
/// `preferenze_notifiche`, `visite`; migrazione 014). La RLS mostra a ogni
/// utente solo le proprie righe; l'utente può cambiare solo `letta_il` ed
/// `esito`. Nei log mai i testi.
class NotificheRepositorySupabase extends NotificheRepository {
  NotificheRepositorySupabase(this._db);

  final SupabaseClient _db;

  static const _colonne =
      'id, tipo, titolo, testo, riferimento, orario, letta_il, esito';

  /// Tipi mostrati anche come notifica locale all'apertura.
  static const _tipiDaConsegnare = [
    'commento',
    'nuovo_piano',
    'visita_fissata',
    'visita_spostata',
    'visita_annullata',
    'visita_prenotata',
    'finestra_prenotazione',
    'inattivita',
  ];

  String? get _uid => _db.auth.currentUser?.id;

  Future<T> _chiama<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw traduciErrore(e);
    }
  }

  static DateTime? _data(Object? v) =>
      v == null ? null : DateTime.parse(v as String).toLocal();

  static Notifica _daRiga(Map<String, dynamic> r) => Notifica(
    id: r['id'] as String,
    tipo: TipoNotifica.daDb(r['tipo'] as String?),
    titolo: r['titolo'] as String,
    testo: r['testo'] as String?,
    riferimento:
        (r['riferimento'] as Map?)?.cast<String, dynamic>() ?? const {},
    orario: _data(r['orario'])!,
    lettaIl: _data(r['letta_il']),
    consegnata: r['esito'] != 'programmata',
  );

  String get _adesso => DateTime.now().toUtc().toIso8601String();

  @override
  Future<List<Notifica>> elenco({int limite = 50}) => _chiama(() async {
    final righe = await _db
        .from('notifiche')
        .select(_colonne)
        .order('orario', ascending: false)
        .limit(limite);
    return [for (final r in righe) _daRiga(r)];
  });

  @override
  Future<int> nonLette() => _chiama(() async {
    final r = await _db
        .from('notifiche')
        .select('id')
        .isFilter('letta_il', null)
        .count(CountOption.exact);
    return r.count;
  });

  @override
  Future<void> segnaLetta(String id) => _chiama(() async {
    await _db
        .from('notifiche')
        .update({'letta_il': _adesso})
        .eq('id', id)
        .isFilter('letta_il', null);
    notifyListeners();
  });

  @override
  Future<void> segnaTutteLette() => _chiama(() async {
    await _db
        .from('notifiche')
        .update({'letta_il': _adesso})
        .isFilter('letta_il', null);
    notifyListeners();
  });

  @override
  Future<List<Notifica>> daConsegnare() => _chiama(() async {
    final dal = DateTime.now()
        .subtract(const Duration(days: 7))
        .toUtc()
        .toIso8601String();
    final righe = await _db
        .from('notifiche')
        .select(_colonne)
        .eq('esito', 'programmata')
        .isFilter('letta_il', null)
        .inFilter('tipo', _tipiDaConsegnare)
        .gte('orario', dal)
        .order('orario');
    return [for (final r in righe) _daRiga(r)];
  });

  @override
  Future<void> segnaConsegnate(Iterable<String> ids) => _chiama(() async {
    if (ids.isEmpty) return;
    await _db
        .from('notifiche')
        .update({'esito': 'inviata'})
        .inFilter('id', ids.toList());
  });

  @override
  Future<PreferenzeNotifiche> preferenze() => _chiama(() async {
    final r = await _db
        .from('preferenze_notifiche')
        .select('promemoria_pasti, promemoria_visite, pasti_attivi')
        .eq('utente_id', _uid ?? '')
        .maybeSingle();
    if (r == null) return const PreferenzeNotifiche();
    return PreferenzeNotifiche(
      promemoriaPasti: r['promemoria_pasti'] as bool? ?? true,
      promemoriaVisite: r['promemoria_visite'] as bool? ?? true,
      pastiDisattivati: PreferenzeNotifiche.disattivatiDaDb(r['pasti_attivi']),
    );
  });

  @override
  Future<void> salvaPreferenze(PreferenzeNotifiche p) => _chiama(() async {
    await _db.from('preferenze_notifiche').upsert({
      'utente_id': _uid,
      'promemoria_pasti': p.promemoriaPasti,
      'promemoria_visite': p.promemoriaVisite,
      'pasti_attivi': p.pastiAttiviDb,
    });
    notifyListeners();
  });

  @override
  Future<DateTime?> prossimaVisita(String pazienteId) => _chiama(() async {
    final r = await _db
        .from('visite')
        .select('inizio')
        .eq('paziente_id', pazienteId)
        .inFilter('stato', ['fissata', 'prenotata'])
        .gt('inizio', _adesso)
        .order('inizio')
        .limit(1)
        .maybeSingle();
    return _data(r?['inizio']);
  });

  @override
  Future<int> aggiornaAvvisiInattivita() => _chiama(() async {
    final n = await _db.rpc('genera_avvisi_inattivita');
    final nuovi = (n as num?)?.toInt() ?? 0;
    if (nuovi > 0) notifyListeners();
    return nuovi;
  });
}
