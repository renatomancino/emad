import '../../domain/modelli/paziente.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/regole/commenti.dart';
import '../../domain/repository/commenti_repository.dart';
import '../../domain/repository/pazienti_repository.dart';
import 'check_in_repository_finto.dart';
import 'pazienti_repository_finto.dart';

/// Commenti in memoria (test e `CENATO_RUOLO_FINTO`), con le stesse regole
/// della migrazione 012: testo 1-500 caratteri, modifica entro 15 minuti,
/// niente commenti a un paziente archiviato, notifica al paziente.
class CommentiRepositoryFinto extends CommentiRepository {
  CommentiRepositoryFinto(this.checkIn, {this.dati});

  final CheckInRepositoryFinto checkIn;
  final DatiFinti? dati;

  /// Con `true` le operazioni falliscono come un errore di rete.
  bool nonRaggiungibile = false;

  /// Notifiche "nuovo commento" create (RF_GN_6): paziente e check-in.
  final List<({String pazienteId, String checkInId})> notifiche = [];

  /// Come il trigger della migrazione 012: riga in `notifiche` (RF_GN_6).
  void Function(String pazienteId, String checkInId)? alNuovoCommento;

  DateTime Function() get adesso => checkIn.adesso;

  void _controlla() {
    if (nonRaggiungibile) {
      throw const ErroreOperazione(
        'Connessione non riuscita. Controlla la rete e riprova.',
        codice: 'rete',
      );
    }
  }

  void _valida(String testo) {
    final errore = validaCommento(testo);
    if (errore != null) throw ErroreOperazione(errore, codice: 'testo');
  }

  @override
  Future<CommentoCheckIn> crea(String checkInId, String testo) async {
    _controlla();
    _valida(testo);
    final pazienteId = checkIn.pazienteDelCheckIn(checkInId);
    if (pazienteId == null) {
      throw const ErroreOperazione('Check-in non trovato.', codice: 'permesso');
    }
    final paziente = dati?.pazienti.where((p) => p.id == pazienteId);
    if (paziente != null &&
        paziente.isNotEmpty &&
        paziente.first.stato != StatoPaziente.attivo) {
      throw const ErroreOperazione(
        'Il paziente è archiviato: riattivalo per commentare.',
        codice: 'archiviato',
      );
    }
    final c = checkIn.commenta(checkInId, testo.trim(), il: adesso());
    notifiche.add((pazienteId: pazienteId, checkInId: checkInId));
    alNuovoCommento?.call(pazienteId, checkInId);
    checkIn.avvisa();
    notifyListeners();
    return c;
  }

  @override
  Future<CommentoCheckIn> modifica(String commentoId, String testo) async {
    _controlla();
    _valida(testo);
    final trovato = checkIn.commento(commentoId);
    if (trovato == null ||
        !commentoModificabile(trovato.commento.creatoIl, adesso())) {
      throw const ErroreOperazione(
        'Sono passati più di $minutiModificaCommento minuti: il commento non '
        'si può più modificare.',
        codice: 'modifica_scaduta',
      );
    }
    final c = checkIn.sostituisciCommento(commentoId, testo.trim());
    checkIn.avvisa();
    notifyListeners();
    return c;
  }

  @override
  Future<int> nonLetti(String pazienteId) async {
    _controlla();
    return checkIn.commentiNonLetti(pazienteId);
  }

  @override
  Future<int> segnaLetti(String pazienteId) async {
    _controlla();
    final n = checkIn.segnaCommentiLetti(pazienteId, adesso());
    if (n > 0) {
      checkIn.avvisa();
      notifyListeners();
    }
    return n;
  }
}
