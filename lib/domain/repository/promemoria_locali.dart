import '../modelli/notifica.dart';

/// Stato del permesso di notifica sul telefono (POST_NOTIFICATIONS su
/// Android 13+).
enum PermessoNotifiche { concesso, negato, nonDisponibile }

/// Notifiche locali del telefono (RNF_IN_2, scelta MVP: docs/notifiche.md).
/// Implementazione reale in `lib/data/notifiche_service.dart`; una finta per
/// i test. Se il permesso è negato nulla fallisce: l'app resta usabile.
abstract class PromemoriaLocali {
  Future<void> inizializza();

  Future<PermessoNotifiche> permesso();

  /// Chiede il permesso (Android 13+); restituisce lo stato dopo la
  /// risposta.
  Future<PermessoNotifiche> chiediPermesso();

  /// Apre le impostazioni di notifica dell'app.
  Future<void> apriImpostazioni();

  /// Sostituisce i promemoria con id in [idDaSostituire] con [promemoria].
  Future<void> programma(
    List<PromemoriaLocale> promemoria, {
    required Iterable<int> idDaSostituire,
  });

  /// Mostra subito una notifica (avvisi letti dal server, notifica di prova).
  Future<void> mostra(PromemoriaLocale notifica);

  /// Annulla tutto (uscita dall'account).
  Future<void> annullaTutti();
}
