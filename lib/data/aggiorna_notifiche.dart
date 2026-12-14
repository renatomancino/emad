import 'package:flutter/foundation.dart';

import '../core/dipendenze.dart';
import '../domain/modelli/check_in.dart';
import '../domain/modelli/notifica.dart';
import '../domain/modelli/piano_alimentare.dart';
import '../domain/regole/check_in.dart' show soloData;
import '../domain/regole/notifiche.dart';
import '../domain/repository/promemoria_locali.dart';

/// Tiene allineate le notifiche del telefono con i dati (UC_GN_1, SC_GN_1):
/// si chiama all'apertura dell'app, al ritorno in primo piano, quando cambia
/// il piano, dopo un check-in e quando cambiano le preferenze.
///
/// - Paziente: riprogramma i promemoria dei pasti dei prossimi 7 giorni e
///   quello della visita; mostra una volta sola come notifica locale gli
///   avvisi nuovi della tabella `notifiche` (commento, nuovo piano, visite).
/// - Nutrizionista: calcola gli avvisi di inattività (RF_GN_3) e li mostra.
///
/// Non lancia mai: senza rete o senza permesso l'app resta usabile.
class AggiornaNotifiche {
  AggiornaNotifiche(this.dip, {DateTime Function()? adesso})
    : adesso = adesso ?? DateTime.now;

  final Dipendenze dip;
  final DateTime Function() adesso;

  Future<void>? _inCorso;
  bool _ancora = false;

  /// Base degli id delle notifiche locali per gli avvisi letti dal server.
  static const _baseAvvisi = 3000;

  /// Una sola esecuzione alla volta; le richieste arrivate nel frattempo ne
  /// producono una sola in più.
  Future<void> paziente() => _inSerie(_paziente);

  Future<void> nutrizionista() => _inSerie(_nutrizionista);

  Future<void> _inSerie(Future<void> Function() f) async {
    if (_inCorso != null) {
      _ancora = true;
      return _inCorso;
    }
    do {
      _ancora = false;
      _inCorso = f();
      try {
        await _inCorso;
      } catch (e) {
        debugPrint('Aggiornamento notifiche non riuscito: ${e.runtimeType}');
      } finally {
        _inCorso = null;
      }
    } while (_ancora);
  }

  Future<void> _paziente() async {
    final id = await dip.collegamento.mioPazienteId();
    final locali = dip.promemoria;
    if (id == null) {
      await locali.programma(
        const [],
        idDaSostituire: [...idPromemoriaPasti, idPromemoriaVisita],
      );
      return;
    }
    final adesso = this.adesso();
    final r = await Future.wait<Object?>([
      dip.notifiche.preferenze(),
      dip.piani.corrente(id),
      dip.checkIn.delGiorno(id, soloData(adesso)),
    ]);
    final preferenze = r[0] as PreferenzeNotifiche;
    await locali.programma(
      promemoriaPasti(
        piano: r[1] as PianoAlimentare?,
        preferenze: preferenze,
        adesso: adesso,
        pastiSegnatiOggi: pastiSegnati(r[2] as List<CheckIn>),
      ),
      idDaSostituire: idPromemoriaPasti,
    );
    // Le visite già finite diventano Svolte e, se la finestra di
    // prenotazione si è aperta, nasce l'avviso "puoi prenotare" (RF_GN_5):
    // senza cron sul piano gratuito lo si fa qui, all'apertura dell'app. Senza
    // rete si va avanti con ciò che c'è.
    try {
      await dip.agenda.segnaVisiteSvolte();
      await dip.agenda.avvisiFinestra();
    } catch (_) {}
    DateTime? visita;
    try {
      visita = await dip.notifiche.prossimaVisita(id);
    } catch (_) {}
    final v = promemoriaVisita(
      inizioVisita: visita,
      preferenze: preferenze,
      adesso: adesso,
    );
    await locali.programma([?v], idDaSostituire: const [idPromemoriaVisita]);
    await _consegna();
  }

  Future<void> _nutrizionista() async {
    await dip.notifiche.aggiornaAvvisiInattivita();
    await _consegna();
  }

  /// Avvisi nuovi della tabella `notifiche` -> notifica locale, una volta.
  /// Senza permesso non si segna nulla come consegnato: restano
  /// 'programmata' e arrivano sul telefono appena il permesso c'è (la
  /// campanella li mostra comunque).
  Future<void> _consegna() async {
    if (await dip.promemoria.permesso() != PermessoNotifiche.concesso) return;
    final nuove = await dip.notifiche.daConsegnare();
    if (nuove.isEmpty) return;
    for (final (i, n) in nuove.indexed) {
      await dip.promemoria.mostra(
        PromemoriaLocale(
          id: _baseAvvisi + i % 100,
          quando: adesso(),
          titolo: titoloNotifica,
          testo: n.titolo,
        ),
      );
    }
    await dip.notifiche.segnaConsegnate(nuove.map((n) => n.id));
  }
}
