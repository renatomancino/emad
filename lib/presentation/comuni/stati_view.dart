import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../core/costanti/testi.dart';
import '../../core/tema/tema.dart';
import 'componenti.dart';

/// Stato di caricamento (CLAUDE.md, "Come lavorare": caricamento, vuoto,
/// errore). Al posto della sola rotellina, schede "scheletro" che
/// luccicano (pacchetto `skeletonizer`, ispirato agli *skeleton/shimmer* di
/// 21st.dev): si capisce subito che cosa sta arrivando. Il messaggio resta
/// per gli screen reader e sotto le schede.
class CaricamentoView extends StatelessWidget {
  const CaricamentoView({super.key, this.messaggio = Testi.caricamento});

  final String messaggio;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    // Scorrevole come gli altri stati: dentro una scheda molto bassa (testo
    // grande, schermo piccolo) non va in overflow.
    return Semantics(
      liveRegion: true,
      label: messaggio,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Skeletonizer(
                effect: ShimmerEffect(
                  baseColor: c.bordo,
                  highlightColor: c.superficie,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Bone.circle(size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Bone.text(
                                      words: 2,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    const Bone.text(words: 4),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.primario,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    messaggio,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: c.testoSecondario),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Stato vuoto: icona, titolo, messaggio e un'azione facoltativa
/// (es. "Invita un paziente" quando l'elenco è vuoto, UC_GI_3 flusso 2.1).
class StatoVuotoView extends StatelessWidget {
  const StatoVuotoView({
    super.key,
    required this.icona,
    required this.titolo,
    required this.messaggio,
    this.etichettaAzione,
    this.onAzione,
  });

  final IconData icona;
  final String titolo;
  final String messaggio;
  final String? etichettaAzione;
  final VoidCallback? onAzione;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconaTonale(icona: icona, dimensione: 80),
            const SizedBox(height: 20),
            Text(titolo, textAlign: TextAlign.center, style: testo.titleLarge),
            const SizedBox(height: 8),
            Text(
              messaggio,
              textAlign: TextAlign.center,
              style: testo.bodyLarge?.copyWith(color: c.testoSecondario),
            ),
            if (etichettaAzione != null && onAzione != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onAzione, child: Text(etichettaAzione!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Errore con pulsante "Riprova" (RNF_A_2: messaggi chiari, nessuna chiusura).
/// Chi la usa deve conservare ciò che l'utente ha già inserito.
class ErroreView extends StatelessWidget {
  const ErroreView({
    super.key,
    this.messaggio = Testi.erroreRete,
    required this.onRiprova,
  });

  final String messaggio;
  final VoidCallback onRiprova;

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    final c = context.colori;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconaTonale(
              icona: Icons.cloud_off_outlined,
              colore: c.errore,
              sfondo: c.erroreTonale,
              dimensione: 80,
            ),
            const SizedBox(height: 20),
            Text(
              Testi.erroreGenerico,
              textAlign: TextAlign.center,
              style: testo.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              messaggio,
              textAlign: TextAlign.center,
              style: testo.bodyLarge?.copyWith(color: c.testoSecondario),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onRiprova,
              icon: const Icon(Icons.refresh),
              label: const Text(Testi.riprova),
            ),
          ],
        ),
      ),
    );
  }
}
