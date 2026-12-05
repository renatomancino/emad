import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/modelli/check_in.dart';
import '../../domain/modelli/piano_alimentare.dart';

/// Colore e icona di ogni stato del check-in, uguali in Oggi e nello storico
/// (scheda Storico: "stessi colori della schermata Oggi"). Il colore non è
/// mai l'unica informazione: c'è sempre anche l'icona e il nome (RNF_U_3).
extension StileCheckIn on StatoCheckIn {
  IconData get icona => switch (this) {
    StatoCheckIn.seguito => Icons.check_circle,
    StatoCheckIn.alternativa => Icons.swap_horiz,
    StatoCheckIn.fuoriPiano => Icons.local_pizza_outlined,
    StatoCheckIn.saltato => Icons.do_not_disturb_on_outlined,
  };

  /// Colore dello stato: verde per i pasti seguiti, giallo per il fuori
  /// piano, grigio per il saltato (un'informazione, non un rimprovero).
  Color colore(BuildContext context) {
    final c = context.colori;
    return switch (this) {
      StatoCheckIn.seguito => c.semaforoVerde,
      StatoCheckIn.alternativa => c.primario,
      StatoCheckIn.fuoriPiano => c.semaforoGiallo,
      StatoCheckIn.saltato => c.testoSecondario,
    };
  }
}

/// Icona di ogni tipo di pasto, uguale in Oggi, Dieta e storico.
extension IconaPasto on TipoPasto {
  IconData get icona => switch (this) {
    TipoPasto.colazione => Icons.free_breakfast_outlined,
    TipoPasto.spuntino => Icons.eco_outlined,
    TipoPasto.pranzo => Icons.lunch_dining_outlined,
    TipoPasto.merenda => Icons.cookie_outlined,
    TipoPasto.cena => Icons.dinner_dining_outlined,
  };
}

/// Pillola compatta con icona e nome dello stato (riepilogo e storico).
class PillolaStato extends StatelessWidget {
  const PillolaStato({super.key, required this.stato, this.testo});

  /// `null` = pasto non ancora segnato.
  final StatoCheckIn? stato;

  /// Testo al posto del nome dello stato (es. il tipo di pasto).
  final String? testo;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final s = stato;
    final colore = s?.colore(context) ?? c.testoSecondario;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: s == null ? c.superficieAlta : colore.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            s?.icona ?? Icons.radio_button_unchecked,
            size: 18,
            color: colore,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              testo ?? s?.etichetta ?? 'Da segnare',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: s == null ? c.testoSecondario : c.testo),
            ),
          ),
        ],
      ),
    );
  }
}
