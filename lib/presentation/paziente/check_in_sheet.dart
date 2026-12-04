import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/modelli/piano_alimentare.dart';
import '../../domain/regole/calcoli_piano.dart';
import '../../domain/regole/check_in.dart';
import '../comuni/controlli.dart';
import '../nutrizionista/alimenti/ricerca_alimento.dart' show formattaValore;

/// Fogli dal basso del check-in (UC_GD_1, flussi 3.1–3.8). Restituiscono la
/// scelta del paziente oppure `null` se chiude senza scegliere: in quel caso
/// non si invia nulla.

/// "Alternativa" (flusso 3.1–3.4): elenco delle **sole** alternative
/// previste dal nutrizionista per il pasto (RF_GD_2, niente testo libero).
/// Un tocco sceglie: restituisce l'id dell'alternativa.
Future<String?> scegliAlternativa(BuildContext context, PastoPiano pasto) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final testo = Theme.of(context).textTheme;
      final c = context.colori;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            key: const Key('foglio-alternative'),
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(
                '${pasto.tipo.etichetta}: che cosa hai mangiato al posto del '
                'previsto?',
                style: testo.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Puoi scegliere solo tra le alternative del tuo piano.',
                style: testo.bodyMedium?.copyWith(color: c.testoSecondario),
              ),
              for (final v in pasto.voci)
                if (v.alternative.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Al posto di ${v.alimento.nome} '
                    '(${formattaValore(v.quantitaG)} g)',
                    style: testo.labelLarge?.copyWith(color: c.testoSecondario),
                  ),
                  for (final a in v.alternative)
                    if (a.id != null)
                      ListTile(
                        key: Key('alternativa-${a.id}'),
                        contentPadding: EdgeInsets.zero,
                        minTileHeight: 56,
                        leading: Icon(Icons.swap_horiz, color: c.primario),
                        title: Text(a.alimento.nome),
                        subtitle: Text(
                          '${formattaValore(a.quantitaG)} g · '
                          '${formattaValore(macroVoce(a.alimento, a.quantitaG).kcal)} kcal',
                        ),
                        onTap: () => Navigator.of(context).pop(a.id),
                      ),
                ],
            ],
          ),
        ),
      );
    },
  );
}

/// Scelta di "Fuori piano" o "Saltato": nota breve facoltativa ed
/// eventuale etichetta rapida.
class SceltaNota {
  const SceltaNota({this.etichetta, this.nota});

  final String? etichetta;
  final String? nota;
}

/// "Fuori piano" (flusso 3.5): nota breve (RF_GD_7). Le etichette rapide le
/// aggiunge la scheda "Pasto extra e fuori piano rapido".
Future<SceltaNota?> scegliFuoriPiano(
  BuildContext context,
  PastoPiano pasto, {
  SceltaNota? iniziale,
}) => showModalBottomSheet<SceltaNota>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _FoglioNota(
    titolo: '${pasto.tipo.etichetta} fuori piano',
    descrizione: 'Scrivi in breve che cosa hai mangiato.',
    etichettaPulsante: 'Salva',
    notaObbligatoria: true,
    iniziale: iniziale,
  ),
);

/// "Saltato" (flusso 3.7–3.8): si conferma, la nota è facoltativa.
Future<SceltaNota?> confermaSaltato(BuildContext context, PastoPiano pasto) =>
    showModalBottomSheet<SceltaNota>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _FoglioNota(
        titolo: 'Hai saltato ${pasto.tipo.etichetta.toLowerCase()}?',
        descrizione:
            'Il tuo nutrizionista lo vedrà. Se vuoi, aggiungi il motivo.',
        etichettaPulsante: 'Conferma',
        notaObbligatoria: false,
      ),
    );

/// Foglio con campo nota e pulsante di conferma. Il campo resta visibile
/// sopra la tastiera.
class _FoglioNota extends StatefulWidget {
  const _FoglioNota({
    required this.titolo,
    required this.descrizione,
    required this.etichettaPulsante,
    required this.notaObbligatoria,
    this.iniziale,
  });

  final String titolo;
  final String descrizione;
  final String etichettaPulsante;

  /// Con `true` il pulsante si attiva solo con una nota scritta.
  final bool notaObbligatoria;
  final SceltaNota? iniziale;

  @override
  State<_FoglioNota> createState() => _FoglioNotaState();
}

class _FoglioNotaState extends State<_FoglioNota> {
  late final _nota = TextEditingController(text: widget.iniziale?.nota ?? '');

  @override
  void initState() {
    super.initState();
    // Il pulsante si attiva/disattiva mentre si scrive.
    _nota.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  bool get _valida =>
      !widget.notaObbligatoria || pulisciNota(_nota.text) != null;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    return Padding(
      // Spazio per la tastiera: il campo non finisce sotto.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.titolo, style: testo.titleMedium),
              const SizedBox(height: 4),
              Text(
                widget.descrizione,
                style: testo.bodyMedium?.copyWith(
                  color: context.colori.testoSecondario,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('campo-nota'),
                controller: _nota,
                maxLength: lunghezzaMassimaNota,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: widget.notaObbligatoria
                      ? 'Nota breve'
                      : 'Nota (facoltativa)',
                ),
              ),
              const SizedBox(height: 8),
              PulsantePrimario(
                etichetta: widget.etichettaPulsante,
                onPressed: _valida
                    ? () =>
                          Navigator.of(context)
                              .pop(SceltaNota(nota: pulisciNota(_nota.text)))
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
