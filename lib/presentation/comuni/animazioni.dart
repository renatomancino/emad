import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

/// Ingresso morbido degli elementi di un elenco (pacchetto
/// `flutter_animate`, ispirato al *blur fade* / *stagger* di 21st.dev): ogni
/// riga compare con una dissolvenza e sale di poco, una dopo l'altra. Breve
/// (≤ 0,6 s in tutto) e rispettosa di "Riduci animazioni" del telefono.
extension EntrataElenco on Widget {
  Widget entrata(BuildContext context, int indice) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return this;
    return animate(delay: (40 * indice.clamp(0, 8)).ms)
        .fadeIn(duration: 260.ms, curve: Curves.easeOut)
        .slideY(begin: 0.08, end: 0, duration: 260.ms, curve: Curves.easeOut);
  }
}
