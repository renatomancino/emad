import '../../domain/modelli/misura_peso.dart';
import '../../domain/regole/andamento.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../../domain/repository/misure_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;

/// Misure di peso in memoria (test e `CENATO_RUOLO_FINTO`), con le regole
/// del database: una misura per giorno, sostituibile solo da chi l'ha
/// inserita.
class MisureRepositoryFinto extends MisureRepository {
  MisureRepositoryFinto({DateTime Function()? adesso})
    : adesso = adesso ?? DateTime.now;

  DateTime Function() adesso;

  /// Utente che registra (il paziente o il nutrizionista simulato).
  String utenteId = 'utente-finto';

  /// Con `true` ogni operazione fallisce come un errore di rete (test).
  bool nonRaggiungibile = false;

  /// Con `true` il primo salvataggio fallisce come un errore di rete
  /// (`CENATO_RETE_FINTA=instabile`).
  bool instabile = false;
  bool _giaFallito = false;

  final Map<String, List<MisuraPeso>> _misure = {};
  int _contatore = 0;

  static const _erroreRete = ErroreOperazione(
    'Connessione non riuscita. Controlla la rete e riprova.',
    codice: 'rete',
  );

  /// Misure di prova senza passare dalle regole.
  void precarica(String pazienteId, Iterable<MisuraPeso> misure) {
    final lista = _misure[pazienteId] ??= [];
    for (final m in misure) {
      lista.add(
        MisuraPeso(
          id: m.id ?? 'mp-${++_contatore}',
          data: soloData(m.data),
          valoreKg: m.valoreKg,
          inseritaDa: m.inseritaDa ?? utenteId,
        ),
      );
    }
  }

  @override
  Future<List<MisuraPeso>> pesi(String pazienteId) async {
    if (nonRaggiungibile) throw _erroreRete;
    return [...?_misure[pazienteId]]..sort((a, b) => a.data.compareTo(b.data));
  }

  @override
  Future<MisuraPeso> registraPeso(
    String pazienteId, {
    required DateTime data,
    required double valoreKg,
    bool sostituisci = false,
  }) async {
    if (nonRaggiungibile) throw _erroreRete;
    if (instabile && !_giaFallito) {
      _giaFallito = true;
      throw _erroreRete;
    }
    if (valoreKg < pesoMinimoKg || valoreKg > pesoMassimoKg) {
      throw const ErroreOperazione('Peso fuori dall\'intervallo accettato.');
    }
    if (soloData(data).isAfter(soloData(adesso()))) {
      throw const ErroreOperazione('Non puoi registrare un peso nel futuro.');
    }
    final lista = _misure[pazienteId] ??= [];
    final giorno = soloData(data);
    final i = lista.indexWhere((m) => m.data == giorno);
    if (i >= 0 && !sostituisci) {
      throw const ErroreOperazione(
        'C\'è già un peso per questo giorno.',
        codice: 'peso_esistente',
      );
    }
    if (i >= 0 && lista[i].inseritaDa != utenteId) {
      throw const ErroreOperazione(
        'Il peso di questo giorno l\'ha inserito un\'altra persona: non '
        'puoi sostituirlo.',
        codice: 'peso_altrui',
      );
    }
    final nuova = MisuraPeso(
      id: i >= 0 ? lista[i].id : 'mp-${++_contatore}',
      data: giorno,
      valoreKg: valoreKg,
      inseritaDa: utenteId,
    );
    if (i >= 0) {
      lista[i] = nuova;
    } else {
      lista.add(nuova);
    }
    notifyListeners();
    return nuova;
  }
}
