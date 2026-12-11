import 'api.dart';

class Kpi {
  const Kpi(this.key, this.label, this.path);
  final String key, label, path;
}

const kpiDefs = [
  Kpi('students', 'Talabalar', '/students'),
  Kpi('groups', 'Guruhlar', '/groups'),
  Kpi('internships', 'Amaliyotlar', '/internships'),
  Kpi('companies', 'Amaliyot joylari', '/companies'),
  Kpi('teachers', "O'qituvchilar", '/teachers'),
  Kpi('placements', 'Biriktirishlar', '/placements'),
  Kpi('submissions', 'Topshiriqlar', '/submissions'),
  Kpi('risk', 'Xavf guruhi', '/reports/risk'),
];

class InternshipRow {
  const InternshipRow(this.name, this.status, this.progress, this.start, this.end);
  final String name, status;
  final double? progress; // 0..1, sanalar bo'lsa
  final DateTime? start, end;
}

class Stats {
  Stats({
    required this.kpi,
    required this.days,
    required this.attendance,
    required this.byCourse,
    required this.internshipStatus,
    required this.submissionStatus,
    required this.submissionSample,
    required this.riskLevels,
    required this.internships,
    required this.updatedAt,
    this.error,
  });

  final Map<String, int?> kpi;
  final List<DateTime> days;
  final List<int?> attendance; // days bilan bir xil uzunlik
  final List<int?> byCourse; // 1..5-kurs; null => ko'rsatilmaydi
  final Map<String, int> internshipStatus;
  final Map<String, int> submissionStatus;
  final int submissionSample;
  final Map<String, int> riskLevels;
  final List<InternshipRow> internships;
  final DateTime updatedAt;
  final String? error;

  int? get attendanceToday => attendance.isEmpty ? null : attendance.last;
  int? get attendanceYesterday => attendance.length < 2 ? null : attendance[attendance.length - 2];

  /// Bosh ekran widgeti uchun (Android/iOS) qisqa ko'rinish
  Dashboard toWidgetDashboard() => Dashboard([
        Metric('students', 'Talabalar', kpi['students'], false),
        Metric('groups', 'Guruhlar', kpi['groups'], false),
        Metric('internships', 'Amaliyotlar', kpi['internships'], false),
        Metric('companies', 'Amaliyot joylari', kpi['companies'], false),
        Metric('attendance', 'Bugungi davomat', attendanceToday, false),
        Metric('submissions', 'Topshiriqlar', kpi['submissions'], false),
        Metric('risk', 'Xavf guruhi', kpi['risk'], true),
      ], const [], updatedAt, error, extra: {'attendance7': attendance});
}

String ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _date(dynamic v) => v is String ? DateTime.tryParse(v) : null;

DateTime? _findDate(Map m, List<String> keys) {
  for (final k in keys) {
    final d = _date(m[k]);
    if (d != null) return d;
  }
  return null;
}

String? _statusField(List<dynamic> items) {
  final maps = items.whereType<Map>();
  if (maps.isEmpty) return null;
  final first = maps.first;
  for (final k in const ['status', 'state', 'statusName', 'riskLevel', 'level', 'risk']) {
    if (first.containsKey(k)) return k;
  }
  return null;
}

class StatsService {
  static Future<Stats> load(AmaliyotApi api) async {
    String? lastError;
    Future<T?> safe<T>(Future<T> f) async {
      try {
        return await f;
      } catch (e) {
        lastError = '$e';
        return null;
      }
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));

    final kpiF = Future.wait(kpiDefs.map((k) => safe(api.count(k.path))));
    final attF = Future.wait(days.map((d) => safe(api.count('/attendance', {'date': ymd(d)}))));
    final courseF = Future.wait([1, 2, 3, 4, 5].map((c) => safe(api.count('/students', {'course': '$c'}))));
    final intF = safe(api.page('/internships', pageSize: 200));
    final subF = safe(api.page('/submissions', pageSize: 200));
    final riskF = safe(api.page('/reports/risk', pageSize: 200));

    final kpiVals = await kpiF;
    final att = await attF;
    var courses = await courseF;
    final intPage = await intF;
    final subPage = await subF;
    final riskPage = await riskF;

    final kpi = {for (var i = 0; i < kpiDefs.length; i++) kpiDefs[i].key: kpiVals[i]};

    // Agar API `course` parametrini e'tiborsiz qoldirsa, barcha qiymatlar jami bilan teng bo'ladi
    final students = kpi['students'];
    final nonNull = courses.whereType<int>().toList();
    if (nonNull.isEmpty || nonNull.every((v) => v == 0) || (nonNull.toSet().length == 1 && nonNull.first == students)) {
      courses = const [];
    }

    // Amaliyotlar holati va jadval
    final intItems = intPage?.items ?? const [];
    final intField = _statusField(intItems);
    final internships = <InternshipRow>[];
    for (final it in intItems.whereType<Map>()) {
      final s = _findDate(it, const ['startDate', 'start_date', 'startsAt', 'beginDate', 'start']);
      final e = _findDate(it, const ['endDate', 'end_date', 'endsAt', 'finishDate', 'end']);
      double? p;
      if (s != null && e != null && e.isAfter(s)) {
        p = (now.difference(s).inMinutes / e.difference(s).inMinutes).clamp(0.0, 1.0);
      }
      internships.add(InternshipRow(AmaliyotApi.nameOf(it),
          intField == null ? '' : (displayValue(it[intField]) ?? ''), p, s, e));
    }
    // Faollar oldinda, keyin yakunlanish sanasi bo'yicha
    internships.sort((a, b) {
      final fa = a.status.toUpperCase() == 'ACTIVE' ? 0 : 1;
      final fb = b.status.toUpperCase() == 'ACTIVE' ? 0 : 1;
      if (fa != fb) return fa.compareTo(fb);
      return (b.progress ?? -1).compareTo(a.progress ?? -1);
    });

    final subItems = subPage?.items ?? const [];
    final subField = _statusField(subItems);
    final riskItems = riskPage?.items ?? const [];
    final riskField = _statusField(riskItems);

    final allFailed = kpiVals.every((v) => v == null) && att.every((v) => v == null);

    return Stats(
      kpi: kpi,
      days: days,
      attendance: att,
      byCourse: courses,
      internshipStatus: intField == null ? const {} : groupBy(intItems, intField),
      submissionStatus: subField == null ? const {} : groupBy(subItems, subField),
      submissionSample: subItems.length,
      riskLevels: riskField == null ? const {} : groupBy(riskItems, riskField),
      internships: internships,
      updatedAt: DateTime.now(),
      error: allFailed ? (lastError ?? 'Tarmoq xatosi') : null,
    );
  }
}
