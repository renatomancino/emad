import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/modelli/storico.dart';
import '../../domain/regole/commenti.dart';
import '../../domain/repository/commenti_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/formato_data.dart';
import '../paziente/check_in_stile.dart';

/// Foglio del check-in per il nutrizionista (UC_GC_1, SC_GC_1, SD_3,
/// RF_GC_1): stato, etichetta e nota del pasto, commenti già scritti con la
/// data e il campo "Scrivi un commento" con le frasi rapide. Un proprio
/// commento si modifica entro 15 minuti. Se l'invio non riesce il foglio
/// resta aperto con il testo e "Riprova". Restituisce `true` se ha salvato.
///
/// Con [solaLettura] (paziente archiviato) si leggono solo i dettagli.
Future<bool> apriCommentoCheckIn(
  BuildContext context, {
  required VoceStorico voce,
  required CommentiRepository repository,
  bool solaLettura = false,
  DateTime Function() adesso = DateTime.now,
}) async {
  final salvato = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _CommentoSheet(
      voce: voce,
      repository: repository,
      solaLettura: solaLettura,
      adesso: adesso,
    ),
  );
  return salvato == true;
}

class _CommentoSheet extends StatefulWidget {
  const _CommentoSheet({
    required this.voce,
    required this.repository,
    required this.solaLettura,
    required this.adesso,
  });

  final VoceStorico voce;
  final CommentiRepository repository;
  final bool solaLettura;
  final DateTime Function() adesso;

  @override
  State<_CommentoSheet> createState() => _CommentoSheetState();
}

class _CommentoSheetState extends State<_CommentoSheet> {
  final _testo = TextEditingController();

  /// Commento in modifica (`null` = commento nuovo).
  CommentoCheckIn? _inModifica;
  String? _errore;
  bool _invio = false;

  /// L'ultimo invio è fallito per la rete: il pulsante dice "Riprova".
  bool _riprova = false;

  @override
  void dispose() {
    _testo.dispose();
    super.dispose();
  }

  void _inserisci(String frase) {
    final attuale = _testo.text.trimRight();
    final nuovo = attuale.isEmpty ? frase : '$attuale $frase';
    _testo.value = TextEditingValue(
      text: nuovo,
      selection: TextSelection.collapsed(offset: nuovo.length),
    );
    setState(() => _errore = null);
  }

  void _modifica(CommentoCheckIn c) {
    _testo.text = c.testo;
    setState(() {
      _inModifica = c;
      _errore = null;
    });
  }

  Future<void> _invia() async {
    final errore = validaCommento(_testo.text);
    if (errore != null) {
      setState(() => _errore = errore);
      return;
    }
    setState(() {
      _invio = true;
      _errore = null;
    });
    try {
      final m = _inModifica;
      if (m?.id != null) {
        await widget.repository.modifica(m!.id!, _testo.text);
      } else {
        await widget.repository.crea(widget.voce.checkIn.id!, _testo.text);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              m == null
                  ? 'Commento inviato: il paziente lo vedrà nello storico.'
                  : 'Commento modificato.',
            ),
          ),
        );
      Navigator.pop(context, true);
    } on ErroreOperazione catch (e) {
      // Il testo resta nel campo: "Riprova" lo reinvia.
      if (!mounted) return;
      setState(() {
        _invio = false;
        _errore = e.messaggio;
        _riprova = e.codice == 'rete' || e.codice == 'db';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    final voce = widget.voce;
    final ci = voce.checkIn;
    final adesso = widget.adesso();
    final dettagli = [
      if (voce.alternativaNome != null) 'Alternativa: ${voce.alternativaNome}',
      if (ci.etichetta != null) 'Etichetta: ${ci.etichetta}',
      if (ci.nota != null && ci.nota!.isNotEmpty) 'Nota: ${ci.nota}',
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${voce.tipo.etichetta} · ${FormatoData.lunga(ci.data)}',
                style: testo.titleLarge,
              ),
              const SizedBox(height: 8),
              PillolaStato(stato: ci.stato),
              for (final d in dettagli)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(d, style: testo.bodyMedium),
                ),
              if (voce.commenti.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Commenti', style: testo.titleSmall),
                for (final m in voce.commenti)
                  Container(
                    key: const Key('commento-esistente'),
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.primarioTonale,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.testo, style: testo.bodyMedium),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                FormatoData.conOra(m.creatoIl),
                                style: testo.bodySmall?.copyWith(
                                  color: c.testoSecondario,
                                ),
                              ),
                            ),
                            if (!widget.solaLettura &&
                                m.id != null &&
                                commentoModificabile(m.creatoIl, adesso))
                              TextButton(
                                key: const Key('modifica-commento'),
                                onPressed: _invio ? null : () => _modifica(m),
                                child: const Text('Modifica'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
              if (widget.solaLettura) ...[
                const SizedBox(height: 16),
                Text(
                  'Paziente archiviato: i commenti sono in sola lettura.',
                  style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
                ),
              ] else ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final f in frasiRapideCommento)
                      ActionChip(
                        label: Text(f),
                        onPressed: _invio ? null : () => _inserisci(f),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('campo-commento'),
                  controller: _testo,
                  enabled: !_invio,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: lunghezzaMassimaCommento,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_errore != null) setState(() => _errore = null);
                  },
                  decoration: InputDecoration(
                    labelText: _inModifica == null
                        ? 'Scrivi un commento'
                        : 'Modifica il commento',
                    errorText: _errore,
                    errorMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const Key('invia-commento'),
                  onPressed: _invio ? null : _invia,
                  icon: _invio
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(
                    _riprova
                        ? 'Riprova'
                        : _inModifica == null
                        ? 'Invia commento'
                        : 'Salva modifica',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Il paziente lo legge nello storico e riceve una notifica; '
                  'non può rispondere.',
                  style: testo.bodySmall?.copyWith(color: c.testoSecondario),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
