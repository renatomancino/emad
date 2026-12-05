import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/modelli/misura_peso.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../nutrizionista/alimenti/ricerca_alimento.dart' show formattaValore;

/// Grafici della sezione Andamento (RF_GM_2) con fl_chart. Riusabili: il
/// paziente li vede in Andamento, il nutrizionista nell'andamento di un suo
/// paziente. Ricevono solo la serie e il periodo, niente repository.

/// Periodo dei grafici (selettore "4 settimane / 3 mesi / tutto").
enum PeriodoGrafico {
  quattroSettimane('4 settimane', 28),
  treMesi('3 mesi', 91),
  tutto('Tutto', null);

  const PeriodoGrafico(this.etichetta, this.giorni);

  final String etichetta;

  /// Giorni del periodo fino a oggi; `null` = dall'inizio del percorso.
  final int? giorni;

  /// Primo giorno del periodo; per [tutto] il più vecchio tra [inizio] e
  /// [oggi].
  DateTime dal(DateTime oggi, {DateTime? inizio}) {
    final g = giorni;
    final o = soloData(oggi);
    if (g == null) return inizio == null ? o : soloData(inizio);
    return DateTime(o.year, o.month, o.day - (g - 1));
  }
}

/// "4/12": etichette brevi dell'asse delle date.
String _dataAsse(DateTime d) => '${d.day}/${d.month}';

/// Linea del peso nel tempo. Con meno di 2 misure nel periodo non si
/// disegna (un grafico con un punto solo confonde): mostra [messaggioVuoto].
class GraficoPeso extends StatelessWidget {
  const GraficoPeso({
    super.key,
    required this.misure,
    required this.dal,
    required this.al,
    this.messaggioVuoto =
        'Registra almeno due pesi in questo periodo per vedere il grafico.',
  });

  final List<MisuraPeso> misure;
  final DateTime dal;
  final DateTime al;
  final String messaggioVuoto;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final testo = Theme.of(context).textTheme;
    final nelPeriodo = [
      for (final m in misure)
        if (!m.data.isBefore(soloData(dal)) && !m.data.isAfter(soloData(al))) m,
    ]..sort((a, b) => a.data.compareTo(b.data));
    if (nelPeriodo.length < 2) {
      return _Messaggio(
        chiave: const Key('peso-pochi-dati'),
        testo: messaggioVuoto,
      );
    }
    final origine = soloData(dal);
    double x(DateTime d) => soloData(d).difference(origine).inDays.toDouble();
    final valori = nelPeriodo.map((m) => m.valoreKg);
    final minimo = valori.reduce((a, b) => a < b ? a : b);
    final massimo = valori.reduce((a, b) => a > b ? a : b);
    // Un po' di margine sopra e sotto, a kg interi.
    final minY = (minimo - 1).floorToDouble();
    final maxY = (massimo + 1).ceilToDouble();
    final larghezza = x(al);
    return Semantics(
      label:
          'Grafico del peso: da ${formattaValore(nelPeriodo.first.valoreKg)} '
          'a ${formattaValore(nelPeriodo.last.valoreKg)} kg',
      child: SizedBox(
        key: const Key('grafico-peso'),
        height: 200,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: larghezza <= 0 ? 1 : larghezza,
            minY: minY,
            maxY: maxY,
            gridData: FlGridData(
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => FlLine(
                color: c.bordo,
                strokeWidth: 1,
                dashArray: const [4, 4],
              ),
            ),
            borderData: FlBorderData(show: false),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => c.testo,
                tooltipBorderRadius: BorderRadius.circular(Raggi.s),
                getTooltipItems: (punti) => [
                  for (final p in punti)
                    LineTooltipItem(
                      '${formattaValore(p.y)} kg\n',
                      testo.labelLarge!.copyWith(color: c.sfondo),
                      children: [
                        TextSpan(
                          text: _dataAsse(
                            origine.add(Duration(days: p.x.round())),
                          ),
                          style: testo.bodySmall?.copyWith(color: c.sfondo),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: ((maxY - minY) / 4).ceilToDouble().clamp(1, 50),
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(
                      v.toInt().toString(),
                      style: testo.bodySmall?.copyWith(
                        color: c.testoSecondario,
                      ),
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  interval: (larghezza / 4).clamp(1, 1000),
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(
                      _dataAsse(origine.add(Duration(days: v.round()))),
                      style: testo.bodySmall?.copyWith(
                        color: c.testoSecondario,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (final m in nelPeriodo) FlSpot(x(m.data), m.valoreKg),
                ],
                color: c.primario,
                barWidth: 3,
                isCurved: true,
                curveSmoothness: 0.25,
                preventCurveOverShooting: true,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                    radius: 4.5,
                    color: c.superficie,
                    strokeWidth: 2.5,
                    strokeColor: c.primario,
                  ),
                ),
                // Area sfumata sotto la linea.
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      c.primario.withValues(alpha: 0.28),
                      c.primario.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre dell'aderenza media per settimana (0–100 %). Le settimane senza
/// indice restano vuote; con meno di [minimoGiorni] giorni di check-in
/// mostra [messaggioVuoto].
class GraficoAderenza extends StatelessWidget {
  const GraficoAderenza({
    super.key,
    required this.settimane,
    required this.giorniConDati,
    this.minimoGiorni = 7,
    this.messaggioVuoto =
        'Servono almeno 7 giorni di check-in per vedere l\'andamento '
        'dell\'aderenza.',
  });

  final List<({DateTime inizio, double? media})> settimane;
  final int giorniConDati;
  final int minimoGiorni;
  final String messaggioVuoto;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    final testo = Theme.of(context).textTheme;
    if (giorniConDati < minimoGiorni ||
        settimane.every((s) => s.media == null)) {
      return _Messaggio(
        chiave: const Key('aderenza-pochi-dati'),
        testo: messaggioVuoto,
      );
    }
    // Con molte settimane si scrive una data ogni tanto.
    final passo = (settimane.length / 5).ceil().clamp(1, 100);
    return Semantics(
      label:
          'Grafico dell\'aderenza settimanale, ultima settimana '
          '${((settimane.last.media ?? 0) * 100).round()}%',
      child: SizedBox(
        key: const Key('grafico-aderenza'),
        height: 200,
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: 100,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: 25,
              getDrawingHorizontalLine: (_) => FlLine(
                color: c.bordo,
                strokeWidth: 1,
                dashArray: const [4, 4],
              ),
            ),
            borderData: FlBorderData(show: false),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => c.testo,
                tooltipBorderRadius: BorderRadius.circular(Raggi.s),
                getTooltipItem: (gruppo, _, barra, _) => BarTooltipItem(
                  settimane[gruppo.x].media == null
                      ? 'Nessun dato'
                      : '${barra.toY.round()}%',
                  testo.labelLarge!.copyWith(color: c.sfondo),
                ),
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  // Spazio per "100%" anche con il testo di sistema più grande.
                  reservedSize: 48,
                  interval: 25,
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(
                      '${v.toInt()}%',
                      style: testo.bodySmall?.copyWith(
                        color: c.testoSecondario,
                      ),
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (v, meta) {
                    final i = v.toInt();
                    if (i < 0 || i >= settimane.length || i % passo != 0) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      child: Text(
                        _dataAsse(settimane[i].inizio),
                        style: testo.bodySmall?.copyWith(
                          color: c.testoSecondario,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < settimane.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: ((settimane[i].media ?? 0) * 100),
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          c.primario.withValues(alpha: 0.55),
                          c.primario,
                        ],
                      ),
                      width: settimane.length > 8 ? 10 : 22,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(8),
                        bottom: Radius.circular(3),
                      ),
                      // Traccia piena fino al 100% dietro ogni barra.
                      backDrawRodData: BackgroundBarChartRodData(
                        show: true,
                        toY: 100,
                        color: c.superficieAlta,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Messaggio guida al posto di un grafico senza abbastanza dati.
class _Messaggio extends StatelessWidget {
  const _Messaggio({required this.chiave, required this.testo});

  final Key chiave;
  final String testo;

  @override
  Widget build(BuildContext context) {
    final c = context.colori;
    return Padding(
      key: chiave,
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Row(
        children: [
          Icon(Icons.insights_outlined, color: c.testoSecondario),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              testo,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: c.testoSecondario),
            ),
          ),
        ],
      ),
    );
  }
}
