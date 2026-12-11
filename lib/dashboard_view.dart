import 'package:material_ui/material_ui.dart';

import 'charts.dart';
import 'endpoints.dart';
import 'explorer.dart';
import 'stats.dart';
import 'theme.dart';

const _kpiStyle = <String, (IconData, Color)>{
  'students': (Icons.school_rounded, kAccent),
  'groups': (Icons.groups_rounded, kViolet),
  'internships': (Icons.work_history_rounded, kCyan),
  'companies': (Icons.apartment_rounded, kPink),
  'teachers': (Icons.co_present_rounded, kLime),
  'placements': (Icons.assignment_ind_rounded, kGreen),
  'submissions': (Icons.task_alt_rounded, kGreen),
  'risk': (Icons.warning_amber_rounded, kAmber),
};

const _weekday = ['Du', 'Se', 'Ch', 'Pa', 'Ju', 'Sh', 'Ya'];

class DashboardView extends StatelessWidget {
  const DashboardView({super.key, required this.stats, required this.error, required this.onRefresh});
  final Stats? stats;
  final String? error;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(12),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (error != null) _ErrorBanner(error!),
          if (s == null && error == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (s != null) ..._build(context, s),
        ],
      ),
    );
  }

  List<Widget> _build(BuildContext context, Stats s) {
    final students = s.kpi['students'];
    final today = s.attendanceToday;
    final yest = s.attendanceYesterday;

    String? attSub;
    Color? attColor;
    if (today != null && yest != null && yest > 0) {
      final d = (today - yest) * 100 / yest;
      attSub = '${d >= 0 ? '▲' : '▼'} ${fmtPct(d.abs())} kechagiga nisbatan';
      attColor = d >= 0 ? kGreen : kRed;
    }
    final riskPct = (students != null && students > 0 && s.kpi['risk'] != null) ? s.kpi['risk']! * 100 / students : null;
    final attPct = (students != null && students > 0 && today != null) ? today * 100 / students : null;

    void open(String path) {
      final ep = endpointByPath(path);
      if (ep != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => EndpointPage(endpoint: ep)));
    }

    final kpis = <Widget>[
      for (final k in kpiDefs)
        KpiCard(
          icon: _kpiStyle[k.key]!.$1,
          color: _kpiStyle[k.key]!.$2,
          label: k.label,
          value: s.kpi[k.key],
          sub: k.key == 'risk' && riskPct != null ? 'talabalarning ${fmtPct(riskPct)}' : null,
          subColor: kAmber,
          onTap: () => open(k.path),
        ),
      KpiCard(
        icon: Icons.how_to_reg_rounded,
        color: kGreen,
        label: 'Bugungi davomat',
        value: today,
        sub: attSub,
        subColor: attColor,
        onTap: () => open('/attendance'),
      ),
    ];

    final charts = <Widget>[
      ChartCard(
        title: 'Davomat dinamikasi',
        subtitle: "So'nggi 7 kun, qayd etilgan davomatlar soni",
        icon: Icons.show_chart_rounded,
        color: kGreen,
        child: TrendChart(
          labels: [for (final d in s.days) '${_weekday[d.weekday - 1]} ${d.day}'],
          values: s.attendance,
        ),
      ),
      ChartCard(
        title: 'Bugungi qamrov',
        subtitle: 'Davomat va xavf guruhi ulushi',
        icon: Icons.donut_large_rounded,
        color: kAmber,
        child: SizedBox(
          height: 170,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            RingGauge(percent: attPct ?? 0, label: 'davomat', color: kGreen),
            RingGauge(percent: riskPct ?? 0, label: 'xavfda', color: kAmber),
          ]),
        ),
      ),
      if (s.byCourse.isNotEmpty)
        ChartCard(
          title: 'Talabalar kurslar kesimida',
          subtitle: 'Jami ${fmtNum(students)} nafar',
          icon: Icons.bar_chart_rounded,
          child: BarsChart(labels: const ['1-kurs', '2-kurs', '3-kurs', '4-kurs', '5-kurs'], values: s.byCourse),
        ),
      if (s.internshipStatus.isNotEmpty)
        ChartCard(
          title: 'Amaliyotlar holati',
          subtitle: '${fmtNum(s.kpi['internships'])} ta amaliyot',
          icon: Icons.pie_chart_rounded,
          color: kCyan,
          child: DonutChart(data: s.internshipStatus, centerLabel: 'amaliyot'),
        ),
      if (s.submissionStatus.isNotEmpty)
        ChartCard(
          title: 'Topshiriqlar holati',
          subtitle: (s.kpi['submissions'] ?? 0) > s.submissionSample
              ? "So'nggi ${fmtNum(s.submissionSample)} ta topshiriq bo'yicha"
              : null,
          icon: Icons.fact_check_rounded,
          color: kViolet,
          child: DonutChart(data: s.submissionStatus, centerLabel: 'topshiriq'),
        ),
      if (s.riskLevels.isNotEmpty)
        ChartCard(
          title: 'Xavf darajalari',
          icon: Icons.report_gmailerrorred_rounded,
          color: kRed,
          child: DistributionBars(data: s.riskLevels),
        ),
    ];

    return [
      ResponsiveGrid(minItemWidth: 155, spacing: 8, children: kpis),
      const SizedBox(height: 12),
      ResponsiveGrid(minItemWidth: 340, spacing: 12, children: charts),
      if (s.internships.isNotEmpty) ...[
        const SizedBox(height: 12),
        ChartCard(
          title: 'Amaliyotlar jarayoni',
          subtitle: 'Faol amaliyotlar va muddat bo\'yicha bajarilishi',
          icon: Icons.timeline_rounded,
          color: kCyan,
          child: Column(children: [for (final r in s.internships.take(8)) _InternshipProgress(r)]),
        ),
      ],
    ];
  }
}

class _InternshipProgress extends StatelessWidget {
  const _InternshipProgress(this.r);
  final InternshipRow r;

  @override
  Widget build(BuildContext context) {
    final active = r.status.toUpperCase() == 'ACTIVE';
    final c = active ? kGreen : kMuted;
    String d(DateTime x) => '${x.day.toString().padLeft(2, '0')}.${x.month.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(active ? Icons.play_circle_fill_rounded : Icons.check_circle_rounded, size: 15, color: c),
          const SizedBox(width: 6),
          Expanded(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
          if (r.status.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(20)),
              child: Text(humanize(r.status), style: TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w600)),
            ),
        ]),
        if (r.progress != null) ...[
          const SizedBox(height: 5),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: r.progress,
                  minHeight: 6,
                  backgroundColor: kSurface2,
                  valueColor: AlwaysStoppedAnimation(active ? kCyan : kMuted),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('${d(r.start!)} – ${d(r.end!)}  ${fmtPct(r.progress! * 100)}',
                style: const TextStyle(color: kMuted, fontSize: 10.5)),
          ]),
        ],
      ]),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.msg);
  final String msg;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: kRed.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          const Icon(Icons.error_outline, color: kRed, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(msg, style: const TextStyle(color: kRed, fontSize: 12))),
        ]),
      );
}
