import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dipendenze.dart';
import '../../core/tema/tema.dart';
import '../../domain/modelli/notifica.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/regole/notifiche.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../../domain/repository/promemoria_locali.dart';
import '../comuni/stati_view.dart';

/// Testi della schermata Promemoria.
abstract final class TestiPromemoria {
  static const titolo = 'Promemoria';
  static const generale = 'Promemoria dei pasti';
  static const generaleSotto = 'Un avviso all\'ora di ogni pasto del piano';
  static const visite = 'Promemoria delle visite';
  static const visiteSotto =
      'Il giorno prima, $orePromemoriaVisita ore prima della visita';
  static const permessoNegato =
      'Le notifiche di Cenato sono disattivate sul telefono, quindi i '
      'promemoria non arrivano. Puoi attivarle da Impostazioni > App > '
      'Cenato > Notifiche. L\'app funziona comunque.';
  static const apriImpostazioni = 'Apri impostazioni';
  static const consenti = 'Consenti notifiche';
  static const prova = 'Invia una notifica di prova';
  static const testoProva = 'Le notifiche di Cenato funzionano.';
  static const salvataggioFallito =
      'Non sono riuscito a salvare. Controlla la rete e riprova.';
}

/// Impostazione dei promemoria (UC_GN_2, RF_GN_1, RF_GN_2, RF_GN_4):
/// interruttore generale, uno per tipo di pasto con l'orario, uno per le
/// visite. Se il permesso di notifica è negato (Android 13+) spiega come
/// attivarlo senza bloccare nulla. Ogni modifica si salva subito e
/// riprogramma i promemoria (chi ascolta il repository).
class PromemoriaPage extends StatefulWidget {
  const PromemoriaPage({super.key, required this.dip});

  final Dipendenze dip;

  @override
  State<PromemoriaPage> createState() => _PromemoriaPageState();
}

class _PromemoriaPageState extends State<PromemoriaPage>
    with WidgetsBindingObserver {
  PreferenzeNotifiche? _pref;
  PermessoNotifiche? _permesso;
  Object? _errore;
  bool _salvataggio = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _carica();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Di ritorno dalle impostazioni del telefono: rileggo il permesso.
  @override
  void didChangeAppLifecycleState(AppLifecycleState stato) {
    if (stato == AppLifecycleState.resumed) unawaited(_leggiPermesso());
  }

  Future<void> _leggiPermesso() async {
    final p = await widget.dip.promemoria.permesso();
    if (mounted) setState(() => _permesso = p);
  }

  Future<void> _carica() async {
    if (_errore != null) setState(() => _errore = null);
    try {
      final pref = await widget.dip.notifiche.preferenze();
      final permesso = await widget.dip.promemoria.permesso();
      if (!mounted) return;
      setState(() {
        _pref = pref;
        _permesso = permesso;
      });
    } catch (e) {
      if (mounted) setState(() => _errore = e);
    }
  }

  Future<void> _salva(PreferenzeNotifiche nuove) async {
    final prima = _pref;
    setState(() {
      _pref = nuove;
      _salvataggio = true;
    });
    try {
      await widget.dip.notifiche.salvaPreferenze(nuove);
      // Primo interruttore acceso senza permesso: lo chiedo ora.
      if (_permesso == PermessoNotifiche.negato &&
          (nuove.promemoriaPasti || nuove.promemoriaVisite)) {
        final p = await widget.dip.promemoria.chiediPermesso();
        if (mounted) setState(() => _permesso = p);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _pref = prima);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              e is ErroreOperazione && e.codice != 'rete'
                  ? e.messaggio
                  : TestiPromemoria.salvataggioFallito,
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _salvataggio = false);
    }
  }

  Future<void> _consenti() async {
    final p = await widget.dip.promemoria.chiediPermesso();
    if (!mounted) return;
    setState(() => _permesso = p);
    // Android non mostra più la finestra dopo due rifiuti: impostazioni.
    if (p == PermessoNotifiche.negato) {
      await widget.dip.promemoria.apriImpostazioni();
    }
  }

  Future<void> _prova() async {
    await widget.dip.promemoria.mostra(
      PromemoriaLocale(
        id: idNotificaProva,
        quando: DateTime.now(),
        titolo: titoloNotifica,
        testo: TestiPromemoria.testoProva,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(TestiPromemoria.titolo)),
    body: _corpo(),
  );

  Widget _corpo() {
    if (_errore != null) {
      return ErroreView(
        messaggio: 'Non sono riuscito a leggere le impostazioni.',
        onRiprova: _carica,
      );
    }
    final p = _pref;
    if (p == null) return const CaricamentoView();
    final c = context.colori;
    final t = Theme.of(context).textTheme;
    final negato = _permesso == PermessoNotifiche.negato;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (negato)
          Card(
            key: const Key('permesso-negato'),
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            color: c.erroreTonale,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.notifications_off_outlined, color: c.errore),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Notifiche disattivate',
                          style: t.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(TestiPromemoria.permessoNegato, style: t.bodyMedium),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        key: const Key('consenti-notifiche'),
                        onPressed: _consenti,
                        child: const Text(TestiPromemoria.consenti),
                      ),
                      OutlinedButton(
                        onPressed: widget.dip.promemoria.apriImpostazioni,
                        child: const Text(TestiPromemoria.apriImpostazioni),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        _Intestazione('Pasti'),
        SwitchListTile(
          key: const Key('promemoria-pasti'),
          title: const Text(TestiPromemoria.generale),
          subtitle: const Text(TestiPromemoria.generaleSotto),
          value: p.promemoriaPasti,
          onChanged: _salvataggio
              ? null
              : (v) => _salva(p.copyWith(promemoriaPasti: v)),
        ),
        for (final tipo in TipoPasto.values)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: SwitchListTile(
              key: Key('promemoria-${tipo.valoreDb}'),
              title: Text(tipo.etichetta),
              subtitle: Text('alle ${_orario(tipo)}'),
              value: p.pastoAttivo(tipo),
              onChanged: _salvataggio || !p.promemoriaPasti
                  ? null
                  : (v) => _salva(
                      p.copyWith(
                        pastiDisattivati: v
                            ? ({...p.pastiDisattivati}..remove(tipo))
                            : {...p.pastiDisattivati, tipo},
                      ),
                    ),
            ),
          ),
        const Divider(),
        _Intestazione('Visite'),
        SwitchListTile(
          key: const Key('promemoria-visite'),
          title: const Text(TestiPromemoria.visite),
          subtitle: const Text(TestiPromemoria.visiteSotto),
          value: p.promemoriaVisite,
          onChanged: _salvataggio
              ? null
              : (v) => _salva(p.copyWith(promemoriaVisite: v)),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'Le notifiche contengono solo l\'ora del pasto, mai cosa mangiare '
            'o altri dati sulla salute. Ricevi un promemoria solo per i pasti '
            'del tuo piano non ancora segnati.',
            style: t.bodySmall?.copyWith(color: c.testoSecondario),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: OutlinedButton.icon(
            key: const Key('notifica-prova'),
            onPressed: negato ? null : _prova,
            icon: const Icon(Icons.notifications_outlined),
            label: const Text(TestiPromemoria.prova),
          ),
        ),
      ],
    );
  }

  static String _orario(TipoPasto t) {
    final o = orariPromemoriaPasto[t]!;
    return '${o.ora.toString().padLeft(2, '0')}:'
        '${o.minuto.toString().padLeft(2, '0')}';
  }
}

/// Titolo di un gruppo di interruttori.
class _Intestazione extends StatelessWidget {
  const _Intestazione(this.testo);

  final String testo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      testo,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: context.colori.primario,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
