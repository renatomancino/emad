import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dipendenze.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/animazioni.dart';
import '../comuni/commento_view.dart';
import '../comuni/formato_data.dart';
import '../comuni/stati_view.dart';

/// Testi della schermata Commenti (in un punto solo, così i test li trovano).
abstract final class TestiCommenti {
  static const titolo = 'Commenti';
  static const vuotoTitolo = 'Nessun commento';
  static const vuotoMessaggio =
      'Il tuo nutrizionista non ha ancora commentato i tuoi pasti. Quando lo '
      'farà, troverai qui i suoi commenti.';
  static const nonCollegato =
      'Non sei collegato a un nutrizionista: qui vedrai i suoi commenti.';
}

/// Riferimento al check-in commentato: "ven 4 dic · Pranzo".
String riferimentoCommento(CommentoRecente m) =>
    [FormatoData.compatta(m.dataPasto), ?m.tipo?.etichetta].join(' · ');

/// Elenco completo dei commenti del nutrizionista (UC_GC_2, RF_GC_2,
/// NP_1_PAZ), dal più recente, con giorno e pasto del check-in. I commenti
/// nuovi restano evidenziati in questa apertura; aprendo la schermata
/// vengono segnati come letti (il badge sulla voce Andamento si azzera).
/// **Sola lettura**: nessuna risposta, nessuna modifica.
class CommentiPage extends StatefulWidget {
  const CommentiPage({super.key, required this.dip});

  final Dipendenze dip;

  @override
  State<CommentiPage> createState() => _CommentiPageState();
}

class _CommentiPageState extends State<CommentiPage> {
  List<CommentoRecente>? _commenti;
  bool _collegato = true;
  Object? _errore;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    if (_errore != null) setState(() => _errore = null);
    try {
      final id = await widget.dip.collegamento.mioPazienteId();
      final commenti = id == null
          ? const <CommentoRecente>[]
          : await widget.dip.checkIn.ultimiCommenti(id, limite: null);
      if (!mounted) return;
      setState(() {
        _collegato = id != null;
        _commenti = commenti;
      });
      // Apertura = letti. Se fallisce (rete) restano nuovi: si riprova alla
      // prossima apertura, senza disturbare chi legge.
      if (id != null && commenti.any((m) => m.nonLetto)) {
        unawaited(widget.dip.commenti.segnaLetti(id).catchError((_) => 0));
      }
    } catch (e) {
      if (!mounted) return;
      if (_commenti != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                e is ErroreOperazione
                    ? e.messaggio
                    : 'Aggiornamento non riuscito. Riprova.',
              ),
            ),
          );
      } else {
        setState(() => _errore = e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(TestiCommenti.titolo)),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    final errore = _errore;
    if (errore != null) {
      return ErroreView(
        messaggio: errore is ErroreOperazione
            ? errore.messaggio
            : 'Non sono riuscito a caricare i commenti.',
        onRiprova: _carica,
      );
    }
    final commenti = _commenti;
    if (commenti == null) return const CaricamentoView();
    return RefreshIndicator(
      onRefresh: _carica,
      child: commenti.isEmpty
          ? LayoutBuilder(
              builder: (context, vincoli) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: vincoli.maxHeight,
                  child: StatoVuotoView(
                    icona: Icons.chat_bubble_outline,
                    titolo: TestiCommenti.vuotoTitolo,
                    messaggio: _collegato
                        ? TestiCommenti.vuotoMessaggio
                        : TestiCommenti.nonCollegato,
                  ),
                ),
              ),
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: commenti.length,
              itemBuilder: (context, i) {
                final m = commenti[i];
                return CommentoView(
                  key: Key('commento-${m.id ?? i}'),
                  testo: m.testo,
                  riferimento: riferimentoCommento(m),
                  nuovo: m.nonLetto,
                ).entrata(context, i);
              },
            ),
    );
  }
}
