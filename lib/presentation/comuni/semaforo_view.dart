import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/regole/aderenza.dart';
import '../../domain/regole/soglie.dart';

/// Testi del semaforo (RF_GAD_1). Il semaforo è un indicatore di
/// attenzione, non una misura clinica (CLAUDE.md, regola 2).
abstract final class TestiSemaforo {
  static const avviso =
      'Il semaforo indica dove serve attenzione, non è una misura clinica.';

  static String percentuale(double v) => '${(v * 100).round()}%';

  /// Spiegazione con le soglie lette da `soglie.dart` (nessuna copia qui).
  static String get spiegazione =>
      'Colore calcolato sulla media dell\'aderenza degli ultimi '
      '$giorniSemaforo giorni completi (oggi escluso). Seguito e Alternativa '
      'valgono 1, Fuori piano 0,5, Saltato o non segnato 0; i pasti extra non '
      'contano.\n\n'
      'Verde: da ${percentuale(sogliaVerde)}\n'
      'Giallo: da ${percentuale(sogliaGiallo)} a ${percentuale(sogliaVerde)}\n'
      'Rosso: sotto ${percentuale(sogliaGiallo)}\n'
      'Nessun dato: piano non ancora iniziato o paziente appena collegato '
      '(senza check-in nei primi $giorniAttesaPrimoCheckIn giorni del piano).'
      '\n\n$avviso';
}

extension StileSemaforo on Semaforo {
  IconData get icona => switch (this) {
    Semaforo.verde => Icons.check_circle,
    Semaforo.giallo => Icons.error_outline,
    Semaforo.rosso => Icons.warning_amber_rounded,
    Semaforo.nessunDato => Icons.help_outline,
  };

  Color colore(BuildContext context) {
    final c = context.colori;
    return switch (this) {
      Semaforo.verde => c.semaforoVerde,
      Semaforo.giallo => c.semaforoGiallo,
      Semaforo.rosso => c.semaforoRosso,
      Semaforo.nessunDato => c.testoSecondario,
    };
  }
}

/// Pallino del semaforo con icona ed etichetta (mai solo il colore,
/// RNF_U_3). Con [media] mostra anche la percentuale.
class PillolaSemaforo extends StatelessWidget {
  const PillolaSemaforo({
    super.key,
    required this.semaforo,
    this.media,
    this.onTap,
  });

  final Semaforo semaforo;
  final double? media;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colore = semaforo.colore(context);
    final testo = [
      semaforo.etichetta,
      if (media != null && semaforo != Semaforo.nessunDato)
        TestiSemaforo.percentuale(media!),
    ].join(' · ');
    final pillola = Container(
      key: Key('semaforo-${semaforo.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colore.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(semaforo.icona, size: 16, color: colore),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              testo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: colore, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pillola;
    return Semantics(
      button: true,
      label: 'Semaforo ${semaforo.etichetta}: spiegazione',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: pillola,
      ),
    );
  }
}

/// Finestra con la spiegazione del semaforo.
Future<void> mostraSpiegazioneSemaforo(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Come leggere il semaforo'),
        content: SingleChildScrollView(child: Text(TestiSemaforo.spiegazione)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Ho capito'),
          ),
        ],
      ),
    );
