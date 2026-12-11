import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Diagramma kartasi
class ChartCard extends StatelessWidget {
  const ChartCard({super.key, required this.title, required this.icon, required this.child, this.subtitle, this.color});
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = color ?? kAccent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kLine),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: c.withValues(alpha: .15), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 16, color: c),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              if (subtitle != null) Text(subtitle!, style: const TextStyle(color: kMuted, fontSize: 11)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        child,
      ]),
    );
  }
}

/// Ikonali KPI kartasi
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.sub,
    this.subColor,
    this.onTap,
  });
  final IconData icon;
  final Color color;
  final String label;
  final int? value;
  final String? sub;
  final Color? subColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kLine),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color.withValues(alpha: .10), Colors.transparent],
            ),
          ),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(fmtNum(value),
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()])),
                ),
                Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kMuted, fontSize: 11)),
                if (sub != null)
                  Text(sub!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: subColor ?? kMuted, fontSize: 10.5, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Halqa diagramma + legenda
class DonutChart extends StatefulWidget {
  const DonutChart({super.key, required this.data, this.centerLabel = 'Jami', this.height = 170});
  final Map<String, int> data;
  final String centerLabel;
  final double height;

  @override
  State<DonutChart> createState() => _DonutChartState();
}

class _DonutChartState extends State<DonutChart> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    // Juda ko'p bo'lak bo'lsa, kichiklarini "Boshqa"ga birlashtiramiz
    var entries = widget.data.entries.toList();
    if (entries.length > 7) {
      final other = entries.skip(6).fold<int>(0, (a, e) => a + e.value);
      entries = [...entries.take(6), MapEntry('Boshqa', other)];
    }
    final total = entries.fold<int>(0, (a, e) => a + e.value);
    if (total == 0) return const EmptyChart();

    final shown = _touched >= 0 && _touched < entries.length ? entries[_touched] : null;

    return SizedBox(
      height: widget.height,
      child: Row(children: [
        Expanded(
          flex: 5,
          child: Stack(alignment: Alignment.center, children: [
            PieChart(PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: widget.height * .28,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(touchCallback: (event, resp) {
                setState(() {
                  _touched = (!event.isInterestedForInteractions || resp?.touchedSection == null)
                      ? -1
                      : resp!.touchedSection!.touchedSectionIndex;
                });
              }),
              sections: [
                for (var i = 0; i < entries.length; i++)
                  PieChartSectionData(
                    value: entries[i].value.toDouble(),
                    color: kPalette[i % kPalette.length],
                    radius: i == _touched ? 26 : 20,
                    showTitle: false,
                  ),
              ],
            )),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text(fmtNum(shown?.value ?? total),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              SizedBox(
                width: widget.height * .5,
                child: Text(shown == null ? widget.centerLabel : humanize(shown.key),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kMuted, fontSize: 10.5)),
              ),
            ]),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 5,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < entries.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                            color: kPalette[i % kPalette.length], borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(humanize(entries[i].key),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                    ),
                    Text(fmtPct(entries[i].value * 100 / total),
                        style: const TextStyle(color: kMuted, fontSize: 11, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Ustunli diagramma
class BarsChart extends StatelessWidget {
  const BarsChart({super.key, required this.labels, required this.values, this.color = kAccent, this.height = 170});
  final List<String> labels;
  final List<int?> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final maxV = values.whereType<int>().fold<int>(0, math.max);
    if (maxV == 0) return const EmptyChart();
    final top = _niceMax(maxV.toDouble());
    return SizedBox(
      height: height,
      child: BarChart(BarChartData(
        maxY: top,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: top / 4,
          getDrawingHorizontalLine: (_) => FlLine(color: kLine, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: top / 4,
              getTitlesWidget: (v, meta) => Text(_short(v), style: const TextStyle(color: kMuted, fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= labels.length) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(labels[i], style: const TextStyle(color: kMuted, fontSize: 10.5)),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < values.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: (values[i] ?? 0).toDouble(),
                width: 18,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [color.withValues(alpha: .55), color],
                ),
              ),
            ]),
        ],
      )),
    );
  }
}

/// Chiziqli diagramma (masalan, 7 kunlik davomat)
class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.labels, required this.values, this.color = kGreen, this.height = 170});
  final List<String> labels;
  final List<int?> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[
      for (var i = 0; i < values.length; i++)
        if (values[i] != null) FlSpot(i.toDouble(), values[i]!.toDouble()),
    ];
    if (spots.isEmpty) return const EmptyChart();
    final maxV = spots.map((s) => s.y).fold<double>(0, math.max);
    final top = _niceMax(maxV == 0 ? 1 : maxV);
    return SizedBox(
      height: height,
      child: LineChart(LineChartData(
        minY: 0,
        maxY: top,
        minX: 0,
        maxX: (values.length - 1).toDouble(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: top / 4,
          getDrawingHorizontalLine: (_) => FlLine(color: kLine, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: top / 4,
              getTitlesWidget: (v, meta) => Text(_short(v), style: const TextStyle(color: kMuted, fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 22,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= labels.length || v != i.toDouble()) return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(labels[i], style: const TextStyle(color: kMuted, fontSize: 10.5)),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 3,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withValues(alpha: .35), color.withValues(alpha: 0)],
              ),
            ),
          ),
        ],
      )),
    );
  }
}

/// Foiz halqasi (masalan, xavf ulushi)
class RingGauge extends StatelessWidget {
  const RingGauge({super.key, required this.percent, required this.label, this.color = kAmber, this.size = 120});
  final double percent; // 0..100
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: (percent / 100).clamp(0.0, 1.0),
            strokeWidth: 11,
            strokeCap: StrokeCap.round,
            backgroundColor: kSurface2,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(fmtPct(percent), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: const TextStyle(color: kMuted, fontSize: 10.5)),
        ]),
      ]),
    );
  }
}

/// Gorizontal taqsimot chiziqlari (ko'p kategoriyalar uchun ixcham)
class DistributionBars extends StatelessWidget {
  const DistributionBars({super.key, required this.data, this.maxRows = 8});
  final Map<String, int> data;
  final int maxRows;

  @override
  Widget build(BuildContext context) {
    final entries = data.entries.take(maxRows).toList();
    final total = data.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return const EmptyChart();
    final maxV = entries.map((e) => e.value).fold<int>(1, math.max);
    return Column(children: [
      for (var i = 0; i < entries.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(humanize(entries[i].key),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
              ),
              Text('${fmtNum(entries[i].value)}  ·  ${fmtPct(entries[i].value * 100 / total)}',
                  style: const TextStyle(color: kMuted, fontSize: 11)),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: entries[i].value / maxV,
                minHeight: 7,
                backgroundColor: kSurface2,
                valueColor: AlwaysStoppedAnimation(kPalette[i % kPalette.length]),
              ),
            ),
          ]),
        ),
    ]);
  }
}

class EmptyChart extends StatelessWidget {
  const EmptyChart({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox(
        height: 80,
        child: Center(child: Text("Ma'lumot yo'q", style: TextStyle(color: kMuted, fontSize: 12))),
      );
}

double _niceMax(double v) {
  if (v <= 0) return 1;
  final exp = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final m in const [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0]) {
    if (m * exp >= v) return m * exp;
  }
  return 10 * exp;
}

String _short(double v) {
  if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(v % 1e6 == 0 ? 0 : 1)}M';
  if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(v % 1e3 == 0 ? 0 : 1)}k';
  return v.toStringAsFixed(0);
}
