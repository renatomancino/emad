import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';

/// Un commento del nutrizionista (UC_GC_2, RF_GC_2): lo stesso widget nella
/// card "Ultimi commenti" dell'Andamento, nello Storico accanto al check-in
/// e nella schermata Commenti. **Sola lettura**: nessuna risposta, nessuna
/// modifica. Un commento non ancora letto ([nuovo]) ha bordo e etichetta
/// "Nuovo".
class CommentoView extends StatelessWidget {
  const CommentoView({
    super.key,
    required this.testo,
    this.autore = 'Il tuo nutrizionista',
    this.riferimento,
    this.nuovo = false,
  });

  final String testo;

  /// Chi ha scritto: "Il tuo nutrizionista" per il paziente, "Tu, …" per il
  /// nutrizionista.
  final String autore;

  /// Pasto e giorno del check-in commentato, es. "ven 4 dic · Pranzo".
  final String? riferimento;

  /// Non ancora letto dal paziente.
  final bool nuovo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colori;
    return Semantics(
      label: nuovo ? 'Commento nuovo' : 'Commento',
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.primarioTonale,
          borderRadius: BorderRadius.circular(12),
          border: nuovo ? Border.all(color: c.primario, width: 1.5) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              nuovo
                  ? Icons.mark_chat_unread_outlined
                  : Icons.chat_bubble_outline,
              size: 18,
              color: c.primario,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (riferimento != null || nuovo)
                    Row(
                      children: [
                        if (riferimento != null)
                          Expanded(
                            child: Text(
                              riferimento!,
                              style: t.bodySmall?.copyWith(
                                color: c.testoSecondario,
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        if (nuovo)
                          Container(
                            key: const Key('commento-nuovo'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.primario,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Nuovo',
                              style: t.labelSmall?.copyWith(
                                color: c.sulPrimario,
                              ),
                            ),
                          ),
                      ],
                    ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$autore: ',
                          style: t.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(text: testo, style: t.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
