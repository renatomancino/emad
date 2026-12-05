import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import 'design.dart';

/// Una voce della [BarraNavigazione].
class VoceNavigazione {
  const VoceNavigazione({
    required this.icona,
    required this.iconaSelezionata,
    required this.etichetta,
    this.badge = 0,
    this.chiaveBadge,
    this.tooltip,
  });

  final IconData icona;
  final IconData iconaSelezionata;
  final String etichetta;

  /// Numero sul pallino (0 = nessun pallino).
  final int badge;
  final Key? chiaveBadge;
  final String? tooltip;
}

/// Barra inferiore "a isola" delle sezioni (RNF_U_6, NP_1_PAZ, NP_2_NUT),
/// ispirata alle navbar a pillola con indicatore luminoso (*tubelight
/// navbar*) e ai *dock* di 21st.dev, tradotte in Flutter senza dipendenze:
/// - barra sospesa con angoli arrotondati e ombra morbida;
/// - la pillola della voce scelta **scivola** da una voce all'altra, con una
///   lineetta luminosa sopra;
/// - l'icona scelta cresce appena e passa alla versione piena;
/// - etichette sempre visibili, aree di tocco ≥ 48 dp, stato "selezionato"
///   annunciato dagli screen reader.
class BarraNavigazione extends StatelessWidget {
  const BarraNavigazione({
    super.key,
    required this.indice,
    required this.voci,
    required this.onSelezione,
  });

  final int indice;
  final List<VoceNavigazione> voci;
  final ValueChanged<int> onSelezione;

  static const _durata = Duration(milliseconds: 320);
  static const _curva = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    return ColoredBox(
      color: c.sfondo,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.superficie,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: c.bordo),
              boxShadow: [
                BoxShadow(
                  color: c.testo.withValues(alpha: 0.12),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: SizedBox(
              height: 68,
              child: LayoutBuilder(
                builder: (context, vincoli) {
                  final larghezza = vincoli.maxWidth / voci.length;
                  return Stack(
                    children: [
                      // Pillola che scivola sotto la voce scelta.
                      AnimatedPositioned(
                        duration: _durata,
                        curve: _curva,
                        left: larghezza * indice + 6,
                        top: 6,
                        bottom: 6,
                        width: larghezza - 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.primarioTonale,
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                      ),
                      // Lineetta "luminosa" sopra la voce scelta.
                      AnimatedPositioned(
                        duration: _durata,
                        curve: _curva,
                        left: larghezza * indice + larghezza / 2 - 14,
                        top: 0,
                        width: 28,
                        height: 3,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.primario,
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(3),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: c.primario.withValues(alpha: 0.45),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final (i, v) in voci.indexed)
                            Expanded(
                              child: _Voce(
                                voce: v,
                                selezionata: i == indice,
                                onTap: () {
                                  if (i != indice) Aptico.selezione();
                                  onSelezione(i);
                                },
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Voce extends StatelessWidget {
  const _Voce({
    required this.voce,
    required this.selezionata,
    required this.onTap,
  });

  final VoceNavigazione voce;
  final bool selezionata;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final t = Theme.of(context).textTheme;
    final colore = selezionata ? c.primario : c.testoSecondario;
    Widget icona = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (figlio, anim) =>
          ScaleTransition(scale: anim, child: figlio),
      child: Icon(
        selezionata ? voce.iconaSelezionata : voce.icona,
        key: ValueKey(selezionata),
        color: colore,
        size: 24,
      ),
    );
    icona = Badge(
      key: voce.badge > 0 ? voce.chiaveBadge : null,
      isLabelVisible: voce.badge > 0,
      label: Text(voce.badge > 99 ? '99+' : '${voce.badge}'),
      child: icona,
    );
    final contenuto = Semantics(
      button: true,
      selected: selezionata,
      label: voce.tooltip ?? voce.etichetta,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selezionata ? 1.12 : 1,
              duration: BarraNavigazione._durata,
              curve: Curves.easeOutBack,
              child: icona,
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: BarraNavigazione._durata,
              style: (t.labelMedium ?? const TextStyle()).copyWith(
                color: colore,
                fontWeight: selezionata ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(
                voce.etichetta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
    return Material(type: MaterialType.transparency, child: contenuto);
  }
}
