import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/modelli/pasto_extra.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/regole/check_in.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import '../comuni/controlli.dart';
import 'check_in_sheet.dart' show SceltaEtichetta;

/// Tipo di pasto proposto per un pasto extra all'ora [adesso]: così di solito
/// basta toccare un'etichetta e "Salva" (RNF_U_1, 2-3 tocchi).
TipoPasto tipoPerOrario(DateTime adesso) {
  final h = adesso.hour;
  if (h < 10) return TipoPasto.colazione;
  if (h < 12) return TipoPasto.spuntino;
  if (h < 15) return TipoPasto.pranzo;
  if (h < 19) return TipoPasto.merenda;
  return TipoPasto.cena;
}

/// Foglio "+ Pasto extra" (UC_GD_2, RF_GD_6): tipo di pasto, etichetta
/// rapida e nota breve facoltativa (max 140 caratteri).
///
/// Il salvataggio avviene **dentro il foglio** con [salva]: se fallisce il
/// foglio resta aperto con l'avviso e "Riprova", e quanto scelto non si
/// perde (UC_GD_2, flusso 4.1). Restituisce il pasto salvato.
Future<PastoExtra?> segnalaPastoExtra(
  BuildContext context, {
  required DateTime data,
  required DateTime adesso,
  required Future<PastoExtra> Function(PastoExtra) salva,
}) => showModalBottomSheet<PastoExtra>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _FoglioPastoExtra(
    data: data,
    tipoIniziale: tipoPerOrario(adesso),
    salva: salva,
  ),
);

class _FoglioPastoExtra extends StatefulWidget {
  const _FoglioPastoExtra({
    required this.data,
    required this.tipoIniziale,
    required this.salva,
  });

  final DateTime data;
  final TipoPasto tipoIniziale;
  final Future<PastoExtra> Function(PastoExtra) salva;

  @override
  State<_FoglioPastoExtra> createState() => _FoglioPastoExtraState();
}

class _FoglioPastoExtraState extends State<_FoglioPastoExtra> {
  late TipoPasto _tipo = widget.tipoIniziale;
  String? _etichetta;
  final _nota = TextEditingController();
  bool _inCorso = false;
  String? _errore;

  @override
  void initState() {
    super.initState();
    _nota.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  bool get _valido =>
      validaPastoExtra(etichetta: _etichetta, nota: _nota.text) == null;

  Future<void> _salva() async {
    if (_inCorso || !_valido) return;
    setState(() {
      _inCorso = true;
      _errore = null;
    });
    try {
      final salvato = await widget.salva(
        PastoExtra(
          data: widget.data,
          tipo: _tipo,
          etichetta: _etichetta,
          nota: pulisciNota(_nota.text),
        ),
      );
      if (mounted) Navigator.of(context).pop(salvato);
    } on ErroreOperazione catch (e) {
      if (mounted) setState(() => _errore = e.messaggio);
    } catch (_) {
      if (mounted) {
        setState(
          () => _errore =
              'Connessione non riuscita. Controlla la rete e riprova.',
        );
      }
    } finally {
      if (mounted) setState(() => _inCorso = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          key: const Key('foglio-pasto-extra'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Pasto extra', style: testo.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Un pasto non previsto dal piano: il tuo nutrizionista lo '
                'vedrà, ma non cambia la tua aderenza.',
                style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
              ),
              const SizedBox(height: 16),
              Text('Quando', style: testo.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in TipoPasto.values)
                    ChoiceChip(
                      key: Key('tipo-extra-${t.valoreDb}'),
                      label: Text(t.etichetta),
                      selected: _tipo == t,
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: _inCorso
                          ? null
                          : (_) => setState(() => _tipo = t),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Che cosa', style: testo.labelLarge),
              const SizedBox(height: 8),
              SceltaEtichetta(
                selezionata: _etichetta,
                onCambiata: (e) => setState(() => _etichetta = e),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('nota-extra'),
                controller: _nota,
                enabled: !_inCorso,
                maxLength: lunghezzaMassimaNota,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nota (facoltativa)',
                ),
              ),
              if (_errore != null) ...[
                const SizedBox(height: 8),
                MessaggioErrore(
                  messaggio: 'Pasto extra non salvato. $_errore',
                  onRiprova: _inCorso ? null : _salva,
                ),
              ],
              const SizedBox(height: 8),
              PulsantePrimario(
                etichetta: 'Salva',
                inCorso: _inCorso,
                onPressed: _valido ? _salva : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
