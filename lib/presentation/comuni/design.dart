import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';

/// Feedback aptico leggero sulle azioni importanti (check-in, conferme,
/// cambio sezione). Sui telefoni senza vibrazione non fa nulla.
abstract final class Aptico {
  /// Selezione di una voce (pillole, schede, barra di navigazione).
  static void selezione() => HapticFeedback.selectionClick();

  /// Azione confermata (check-in salvato, peso registrato).
  static void conferma() => HapticFeedback.lightImpact();

  /// Azione importante o distruttiva (archiviazione, annullamento).
  static void importante() => HapticFeedback.mediumImpact();
}

/// Illustrazione degli stati vuoti e di errore: cerchi concentrici sfumati,
/// qualche punto decorativo e l'icona al centro. Puramente decorativa.
class IllustrazioneVuota extends StatelessWidget {
  const IllustrazioneVuota({
    super.key,
    required this.icona,
    this.colore,
    this.sfondo,
    this.dimensione = 148,
  });

  final IconData icona;
  final Color? colore;
  final Color? sfondo;
  final double dimensione;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final tinta = colore ?? c.primario;
    final fondo = sfondo ?? c.primarioTonale;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: dimensione,
        child: CustomPaint(
          painter: _CerchiPainter(fondo: fondo, tinta: tinta),
          child: Center(
            child: Container(
              width: dimensione * 0.42,
              height: dimensione * 0.42,
              decoration: BoxDecoration(
                color: c.superficie,
                shape: BoxShape.circle,
                boxShadow: c.ombraLeggera,
              ),
              child: Icon(icona, color: tinta, size: dimensione * 0.2),
            ),
          ),
        ),
      ),
    );
  }
}

class _CerchiPainter extends CustomPainter {
  _CerchiPainter({required this.fondo, required this.tinta});

  final Color fondo;
  final Color tinta;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      centro,
      r,
      Paint()..color = fondo.withValues(alpha: 0.45),
    );
    canvas.drawCircle(centro, r * 0.74, Paint()..color = fondo);
    final punto = Paint()..color = tinta.withValues(alpha: 0.35);
    for (final (angolo, raggio, dim) in const [
      (-0.6, 0.92, 4.0),
      (0.5, 0.86, 3.0),
      (2.3, 0.9, 5.0),
      (3.6, 0.8, 3.0),
    ]) {
      canvas.drawCircle(
        centro + Offset(math.cos(angolo), math.sin(angolo)) * r * raggio,
        dim,
        punto,
      );
    }
  }

  @override
  bool shouldRepaint(_CerchiPainter old) =>
      old.fondo != fondo || old.tinta != tinta;
}

/// Anello di avanzamento animato con un contenuto al centro (es. "3/4").
/// [valore] tra 0 e 1. L'animazione si annulla con "riduci animazioni".
class AnelloProgresso extends StatelessWidget {
  const AnelloProgresso({
    super.key,
    required this.valore,
    this.dimensione = 88,
    this.spessore = 9,
    this.colore,
    this.traccia,
    this.child,
  });

  final double valore;
  final double dimensione;
  final double spessore;
  final Color? colore;
  final Color? traccia;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final senzaAnimazioni =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return SizedBox.square(
      dimension: dimensione,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: valore.clamp(0, 1).toDouble()),
        duration: senzaAnimazioni ? Duration.zero : Durate.lunga * 2,
        curve: Curves.easeOutCubic,
        builder: (context, v, figlio) => CustomPaint(
          painter: _AnelloPainter(
            valore: v,
            spessore: spessore,
            colore: colore ?? c.primario,
            traccia: traccia ?? c.superficieAlta,
          ),
          child: figlio,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _AnelloPainter extends CustomPainter {
  _AnelloPainter({
    required this.valore,
    required this.spessore,
    required this.colore,
    required this.traccia,
  });

  final double valore;
  final double spessore;
  final Color colore;
  final Color traccia;

  @override
  void paint(Canvas canvas, Size size) {
    final rett = (Offset.zero & size).deflate(spessore / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = spessore
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rett, 0, math.pi * 2, false, base..color = traccia);
    if (valore > 0) {
      canvas.drawArc(
        rett,
        -math.pi / 2,
        math.pi * 2 * valore,
        false,
        base..color = colore,
      );
    }
  }

  @override
  bool shouldRepaint(_AnelloPainter old) =>
      old.valore != valore || old.colore != colore || old.traccia != traccia;
}

/// Card in evidenza con sfumatura verde e ombra morbida: in cima alle
/// schermate principali (riepilogo di oggi, peso, dettaglio paziente).
/// Testo e icone dentro usano `sullEroe` tramite [DefaultTextStyle].
class SchedaEroe extends StatelessWidget {
  const SchedaEroe({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Spazi.xl),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final raggio = BorderRadius.circular(Raggi.xl);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: c.sfumaturaEroe,
        borderRadius: raggio,
        boxShadow: c.ombraMorbida,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: raggio,
          child: ClipRRect(
            borderRadius: raggio,
            child: CustomPaint(
              painter: _DecoroEroe(c.sullEroe),
              child: Padding(
                padding: padding,
                child: IconTheme.merge(
                  data: IconThemeData(color: c.sullEroe),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: c.sullEroe),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Due cerchi trasparenti nell'angolo della [SchedaEroe], per dare
/// profondità alla sfumatura.
class _DecoroEroe extends CustomPainter {
  _DecoroEroe(this.colore);

  final Color colore;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = colore.withValues(alpha: 0.06);
    canvas.drawCircle(Offset(size.width, 0), size.height * 0.75, p);
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height),
      size.height * 0.4,
      p,
    );
  }

  @override
  bool shouldRepaint(_DecoroEroe old) => old.colore != colore;
}

/// Titolo di un gruppo di contenuti dentro una pagina, con un'azione
/// facoltativa a destra (es. "Vedi tutti").
class TitoloSezione extends StatelessWidget {
  const TitoloSezione(
    this.testo, {
    super.key,
    this.azione,
    this.onAzione,
    this.padding = const EdgeInsets.fromLTRB(4, Spazi.s, 4, Spazi.s),
  });

  final String testo;
  final String? azione;
  final VoidCallback? onAzione;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(testo, style: t.titleMedium),
            ),
          ),
          if (azione != null && onAzione != null)
            TextButton(onPressed: onAzione, child: Text(azione!)),
        ],
      ),
    );
  }
}

/// Barra di un macronutriente: nome, valore su obiettivo e barra colorata
/// arrotondata. Il colore accompagna sempre il nome.
class BarraMacro extends StatelessWidget {
  const BarraMacro({
    super.key,
    required this.etichetta,
    required this.valore,
    required this.colore,
    this.obiettivo,
    this.unita = 'g',
  });

  final String etichetta;
  final double valore;
  final double? obiettivo;
  final Color colore;
  final String unita;

  static String _num(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final t = Theme.of(context).textTheme;
    final quota = obiettivo == null || obiettivo == 0
        ? 0.0
        : (valore / obiettivo!).clamp(0.0, 1.0);
    final senzaAnimazioni =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: colore, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                etichetta,
                style: t.labelLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            text: '${_num(valore)} $unita',
            style: t.titleMedium,
            children: [
              if (obiettivo != null)
                TextSpan(
                  text: ' / ${_num(obiettivo!)}',
                  style: t.bodySmall?.copyWith(color: c.testoSecondario),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 6,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: quota),
              duration: senzaAnimazioni ? Duration.zero : Durate.lunga * 2,
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                color: colore,
                backgroundColor: colore.withValues(alpha: 0.15),
                minHeight: 6,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Avatar circolare con le iniziali su fondo sfumato. Con [anello] mostra
/// un bordo colorato (es. il colore del semaforo, sempre affiancato dal testo).
class AvatarIniziali extends StatelessWidget {
  const AvatarIniziali({
    super.key,
    required this.nome,
    this.dimensione = 48,
    this.anello,
  });

  final String nome;
  final double dimensione;
  final Color? anello;

  static String iniziali(String nome) {
    final parti = nome
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty && !p.endsWith('.'))
        .toList();
    if (parti.isEmpty) return '?';
    final prima = parti.first.characters.first;
    final seconda = parti.length > 1 ? parti.last.characters.first : '';
    return (prima + seconda).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final interno = Container(
      width: dimensione,
      height: dimensione,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.primarioTonale, c.superficieAlta],
        ),
      ),
      child: Text(
        iniziali(nome),
        style: TextStyle(
          fontFamily: fontTitoli,
          fontWeight: FontWeight.w800,
          fontSize: dimensione * 0.36,
          color: c.primario,
        ),
      ),
    );
    return ExcludeSemantics(
      child: anello == null
          ? interno
          : Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: anello!, width: 2.5),
              ),
              child: interno,
            ),
    );
  }
}

/// Gruppo di voci in una sola card con divisori, come le impostazioni di
/// sistema. Ogni voce è una [VoceGruppo].
class GruppoVoci extends StatelessWidget {
  const GruppoVoci({super.key, required this.voci});

  final List<Widget> voci;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < voci.length; i++) ...[
            if (i > 0) const Divider(indent: 68, height: 1),
            voci[i],
          ],
        ],
      ),
    );
  }
}

/// Voce di un [GruppoVoci]: icona tonale, titolo, sottotitolo e freccia.
class VoceGruppo extends StatelessWidget {
  const VoceGruppo({
    super.key,
    required this.icona,
    required this.titolo,
    this.sottotitolo,
    this.onTap,
    this.colore,
    this.sfondo,
    this.trailing,
  });

  final IconData icona;
  final String titolo;
  final String? sottotitolo;
  final VoidCallback? onTap;
  final Color? colore;
  final Color? sfondo;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: sfondo ?? c.primarioTonale,
                    borderRadius: BorderRadius.circular(Raggi.s + 2),
                  ),
                  child: Icon(icona, size: 22, color: colore ?? c.primario),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titolo,
                      style: t.titleSmall?.copyWith(
                        fontSize: 16,
                        color: colore,
                      ),
                    ),
                    if (sottotitolo != null)
                      Text(
                        sottotitolo!,
                        style: t.bodyMedium?.copyWith(color: c.testoSecondario),
                      ),
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (onTap != null)
                Icon(Icons.chevron_right, color: c.testoSecondario),
            ],
          ),
        ),
      ),
    );
  }
}
