import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_dati;
import 'package:timezone/timezone.dart' as tz;

import '../domain/modelli/notifica.dart';
import '../domain/repository/promemoria_locali.dart';

/// Notifiche locali con `flutter_local_notifications` (RNF_IN_2, scelta
/// MVP: docs/notifiche.md).
///
/// - Canale Android "Promemoria" e permesso POST_NOTIFICATIONS su Android
///   13+, chiesto solo quando serve (Profilo > Promemoria o primo avvio
///   dell'area paziente). Se è negato nulla fallisce: l'app resta usabile.
/// - Promemoria programmati come notifiche **singole** (non ripetute), a un
///   istante assoluto: il fuso orario del telefono non conta. Modalità
///   *inexact*: non serve il permesso degli allarmi esatti (Android 14), in
///   cambio Android può ritardarli di qualche minuto in risparmio energetico.
/// - Nei log solo il tipo di errore, mai i testi.
class NotificheService implements PromemoriaLocali {
  NotificheService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _pronto = false;

  static const _canale = AndroidNotificationDetails(
    'cenato_promemoria',
    'Promemoria',
    channelDescription: 'Promemoria dei check-in, delle visite e avvisi',
    importance: Importance.high,
    priority: Priority.high,
  );
  static const _dettagli = NotificationDetails(
    android: _canale,
    iOS: DarwinNotificationDetails(),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  bool get _supportato =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<T?> _sicuro<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      debugPrint('Notifiche locali: ${e.runtimeType}');
      return null;
    }
  }

  @override
  Future<void> inizializza() async {
    if (_pronto || !_supportato) return;
    await _sicuro(() async {
      tz_dati.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // Su iOS il permesso si chiede con chiediPermesso, non all'avvio.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
      );
      _pronto = true;
    });
  }

  @override
  Future<PermessoNotifiche> permesso() async {
    if (!_supportato) return PermessoNotifiche.nonDisponibile;
    await inizializza();
    final android = _android;
    if (android == null) return PermessoNotifiche.concesso;
    final attive = await _sicuro(android.areNotificationsEnabled);
    return attive == false
        ? PermessoNotifiche.negato
        : PermessoNotifiche.concesso;
  }

  @override
  Future<PermessoNotifiche> chiediPermesso() async {
    if (!_supportato) return PermessoNotifiche.nonDisponibile;
    await inizializza();
    final android = _android;
    if (android != null) {
      // Android 13+: finestra di sistema (una o due volte, poi Android non la
      // mostra più e serve passare dalle impostazioni). Prima di 13: true.
      final ok = await _sicuro(android.requestNotificationsPermission);
      return ok == false
          ? PermessoNotifiche.negato
          : PermessoNotifiche.concesso;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final ok = await _sicuro(
      () async =>
          await ios?.requestPermissions(alert: true, sound: true) ?? false,
    );
    return ok == true ? PermessoNotifiche.concesso : PermessoNotifiche.negato;
  }

  @override
  Future<void> apriImpostazioni() async {
    if (!_supportato) return;
    await _sicuro(_plugin.openAppNotificationSettings);
  }

  @override
  Future<void> programma(
    List<PromemoriaLocale> promemoria, {
    required Iterable<int> idDaSostituire,
  }) async {
    if (!_supportato) return;
    await inizializza();
    for (final id in idDaSostituire) {
      await _sicuro(() => _plugin.cancel(id: id));
    }
    for (final p in promemoria) {
      await _sicuro(
        () => _plugin.zonedSchedule(
          id: p.id,
          title: p.titolo,
          body: p.testo,
          scheduledDate: tz.TZDateTime.from(p.quando, tz.UTC),
          notificationDetails: _dettagli,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        ),
      );
    }
  }

  @override
  Future<void> mostra(PromemoriaLocale notifica) async {
    if (!_supportato) return;
    await inizializza();
    await _sicuro(
      () => _plugin.show(
        id: notifica.id,
        title: notifica.titolo,
        body: notifica.testo,
        notificationDetails: _dettagli,
      ),
    );
  }

  @override
  Future<void> annullaTutti() async {
    if (!_supportato) return;
    await _sicuro(_plugin.cancelAll);
  }
}
