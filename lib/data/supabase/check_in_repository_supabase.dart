import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/modelli/storico.dart';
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

  @override
  Future<PaginaStorico> storico(String pazienteId, {required DateTime al}) =>
      _periodo(
        pazienteId,
        soloData(
          al,
        ).subtract(const Duration(days: CheckInRepository.giorniPerPagina - 1)),
        soloData(al),
      );

  @override
  Future<List<GiornoStorico>> giorni(
    String pazienteId, {
    required DateTime dal,
    required DateTime al,
  }) async => (await _periodo(pazienteId, soloData(dal), soloData(al))).giorni;

  /// Giorni con dati tra [inizio] e [fine] compresi.
  Future<PaginaStorico> _periodo(
    String pazienteId,
    DateTime inizio,
    DateTime fine,
  ) => _chiama(() async {
    // Check-in del periodo con pasto, alternativa scelta e commenti in
    // una sola lettura (join di PostgREST sulle chiavi esterne). La RLS
    // restituisce solo le righe del paziente collegato.
    final righe = await _db
        .from('check_in')
        .select(
          '$_colonne, '
          'pasto:pasti(tipo, orario, giorno_id), '
          'alternativa:alternative(quantita_g, alimento:alimenti(nome)), '
          'commenti(id, testo, creato_il, letto_il)',
        )
        .eq('paziente_id', pazienteId)
        .gte('data', dataDb(inizio))
        .lte('data', dataDb(fine))
        .order('data', ascending: false);
    final extraRighe = await _db
        .from('pasti_extra')
        .select(_colonneExtra)
        .eq('paziente_id', pazienteId)
        .gte('data', dataDb(inizio))
        .lte('data', dataDb(fine))
        .order('creato_il');
    // Pasti previsti dei giorni del piano toccati dai check-in: servono
    // all'indice di aderenza (un pasto non segnato vale 0).
    final giorniPiano = {
      for (final r in righe)
        if ((r['pasto'] as Map?)?['giorno_id'] != null)
          (r['pasto'] as Map)['giorno_id'] as String,
    };
    final pastiPerGiorno = <String, List<String>>{};
    if (giorniPiano.isNotEmpty) {
      final pasti = await _db
          .from('pasti')
          .select('id, giorno_id')
          .inFilter('giorno_id', giorniPiano.toList());
      for (final p in pasti) {
        (pastiPerGiorno[p['giorno_id'] as String] ??= []).add(
          p['id'] as String,
        );
      }
    }
    // Ci sono dati più vecchi? Basta una riga per tabella.
    final prima = await Future.wait([
      _db
          .from('check_in')
          .select('id')
          .eq('paziente_id', pazienteId)
          .lt('data', dataDb(inizio))
          .limit(1),
      _db
          .from('pasti_extra')
          .select('id')
          .eq('paziente_id', pazienteId)
          .lt('data', dataDb(inizio))
          .limit(1),
    ]);

    final voci = <DateTime, List<VoceStorico>>{};
    final previsti = <DateTime, Set<String>>{};
    for (final r in righe) {
      final c = daRiga(r);
      final d = soloData(c.data);
      final pasto = r['pasto'] as Map<String, dynamic>?;
      final alt = r['alternativa'] as Map<String, dynamic>?;
      final giornoId = pasto?['giorno_id'] as String?;
      if (giornoId != null) {
        (previsti[d] ??= {}).addAll(pastiPerGiorno[giornoId] ?? const []);
      }
      (voci[d] ??= []).add(
        VoceStorico(
          checkIn: c,
          tipo: TipoPasto.daDb(pasto?['tipo'] as String?),
          orario: (pasto?['orario'] as String?)?.substring(0, 5),
          alternativaNome: (alt?['alimento'] as Map?)?['nome'] as String?,
          alternativaQuantitaG: (alt?['quantita_g'] as num?)?.toDouble(),
          commenti: [
            for (final m in (r['commenti'] as List? ?? const []))
              CommentoCheckIn(
                id: (m as Map)['id'] as String?,
                testo: m['testo'] as String,
                creatoIl: DateTime.parse(m['creato_il'] as String).toLocal(),
                lettoIl: m['letto_il'] == null
                    ? null
                    : DateTime.parse(m['letto_il'] as String).toLocal(),
              ),
          ]..sort((a, b) => a.creatoIl.compareTo(b.creatoIl)),
        ),
      );
    }
    final extra = [for (final r in extraRighe) extraDaRiga(r)];
    final date = {
      ...voci.keys,
      for (final e in extra) soloData(e.data),
    }.toList()..sort((a, b) => b.compareTo(a));
    return PaginaStorico(
      dal: inizio,
      al: fine,
      altri: prima.any((l) => l.isNotEmpty),
      giorni: [
        for (final d in date)
          GiornoStorico(
            data: d,
            voci: [...?voci[d]]
              ..sort((a, b) => a.tipo.index.compareTo(b.tipo.index)),
            pastiPrevisti: [...?previsti[d]],
            extra: [
              for (final e in extra)
                if (soloData(e.data) == d) e,
            ],
          ),
      ],
    );
  });

  @override
  Future<List<CommentoRecente>> ultimiCommenti(
    String pazienteId, {
    int? limite = 3,
  }) => _chiama(() async {
    // `!inner`: solo i commenti di check-in di questo paziente (filtro sulla
    // tabella collegata); la RLS fa il resto.
    final query = _db
        .from('commenti')
        .select(
          'id, testo, creato_il, letto_il, '
          'check_in!inner(paziente_id, data, pasto:pasti(tipo))',
        )
        .eq('check_in.paziente_id', pazienteId)
        .order('creato_il', ascending: false);
    final righe = limite == null ? await query : await query.limit(limite);
    return [
      for (final r in righe)
        CommentoRecente(
          id: r['id'] as String?,
          testo: r['testo'] as String,
          creatoIl: DateTime.parse(r['creato_il'] as String).toLocal(),
          lettoIl: r['letto_il'] == null
              ? null
              : DateTime.parse(r['letto_il'] as String).toLocal(),
          dataPasto: DateTime.parse((r['check_in'] as Map)['data'] as String),
          tipo: ((r['check_in'] as Map)['pasto'] as Map?)?['tipo'] == null
              ? null
              : TipoPasto.daDb(
                  ((r['check_in'] as Map)['pasto'] as Map)['tipo'] as String,
                ),
        ),
    ];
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
