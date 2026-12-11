import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

final _sharedClient = http.Client();

/// Amaliyot API (faqat GET). Hujjat: https://amaliyot.uznpu.uz/ai/api/
class AmaliyotApi {
  static const baseUrl = 'https://amaliyot.uznpu.uz/ai/api';
  static const client = 'AmaliyotWidget';

  AmaliyotApi(this.token, {http.Client? httpClient}) : _http = httpClient ?? _sharedClient;

  final String token;
  final http.Client _http;

  static String _today() {
    final d = DateTime.now();
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)}';
  }

  /// Widgetda ko'rsatiladigan ko'rsatkichlar. Yangisini qo'shish uchun bitta qator yetarli.
  static List<MetricDef> get metricDefs => [
        const MetricDef('students', 'Talabalar', '/students'),
        const MetricDef('internships', 'Amaliyotlar', '/internships'),
        const MetricDef('companies', 'Amaliyot joylari', '/companies'),
        MetricDef('attendance', 'Bugungi davomat', '/attendance?date=${_today()}'),
        const MetricDef('submissions', 'Topshiriqlar', '/submissions'),
        const MetricDef('risk', 'Xavf guruhi', '/reports/risk', warn: true),
      ];

  Future<dynamic> get(String path, {Map<String, String>? params, bool compact = false}) async {
    final u = Uri.parse('$baseUrl$path');
    final q = <String, String>{...u.queryParameters, if (compact) 'compact': '1', ...?params};
    final uri = u.replace(queryParameters: q.isEmpty ? null : q);
    final res = await _http.get(uri, headers: {
      'Authorization': 'Bearer $token',
      'X-AI-Client': client,
      'Accept': 'application/json',
    }).timeout(const Duration(seconds: 25));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw ApiException("Token noto'g'ri yoki ruxsat yo'q");
    }
    if (res.statusCode == 404) throw ApiException('Topilmadi (404)');
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('HTTP ${res.statusCode}');
    }
    final json = jsonDecode(utf8.decode(res.bodyBytes));
    if (json is Map && json.containsKey('data')) return json['data'];
    return json;
  }

  /// Faqat umumiy sonni olish (eng kichik sahifa bilan)
  Future<int?> count(String path, [Map<String, String>? params]) async =>
      countOf(await get(path, params: {'pageSize': '10', ...?params}, compact: true));

  /// Sahifalangan ro'yxat
  Future<PageResult> page(String path, {int page = 1, int pageSize = 50, String? search, Map<String, String>? params}) async {
    final d = await get(path, params: {
      'page': '$page',
      'pageSize': '$pageSize',
      if (search != null && search.isNotEmpty) 'search': search,
      ...?params,
    });
    return PageResult.from(d);
  }

  /// Javobdan son ajratish: {items,total} | [] | {count...}
  static int? countOf(dynamic d) {
    if (d is List) return d.length;
    if (d is! Map) return null;
    final t = d['total'];
    if (t is num) return t.toInt();
    final items = d['items'];
    if (items is List) return items.length;
    for (final k in const ['count', 'atRisk', 'risk', 'high', 'totalStudents']) {
      final v = d[k];
      if (v is num) return v.toInt();
    }
    return null;
  }

  static List<dynamic> itemsOf(dynamic d) {
    if (d is List) return d;
    if (d is Map && d['items'] is List) return d['items'] as List;
    return const [];
  }

  static String nameOf(dynamic it) {
    if (it is! Map) return '$it';
    for (final k in const ['name', 'title', 'nameUz', 'fullName', 'full_name']) {
      final v = it[k];
      if (v is String && v.isNotEmpty) return v;
    }
    final c = it['company'];
    if (c is Map && c['name'] is String) return c['name'] as String;
    return '#${it['id'] ?? '?'}';
  }

  Future<Dashboard> loadDashboard() async {
    final defs = metricDefs;
    final results = await Future.wait(defs.map((m) async {
      try {
        return _Result(await get(m.path, params: {'pageSize': '10'}, compact: true), null);
      } catch (e) {
        return _Result(null, e is ApiException ? e.message : e.toString());
      }
    }));

    final metrics = <Metric>[];
    var ok = 0;
    String? lastError;
    List<Internship> internships = const [];
    for (var i = 0; i < defs.length; i++) {
      final r = results[i];
      if (r.error == null) {
        ok++;
      } else {
        lastError = r.error;
      }
      metrics.add(Metric(defs[i].key, defs[i].label, r.error == null ? countOf(r.data) : null, defs[i].warn));
      if (defs[i].key == 'internships' && r.error == null) {
        internships = itemsOf(r.data)
            .take(5)
            .map((it) => Internship(nameOf(it), it is Map ? '${it['status'] ?? ''}' : ''))
            .toList();
      }
    }
    return Dashboard(metrics, internships, DateTime.now(), ok == 0 ? lastError : null);
  }
}

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _Result {
  _Result(this.data, this.error);
  final dynamic data;
  final String? error;
}

class MetricDef {
  const MetricDef(this.key, this.label, this.path, {this.warn = false});
  final String key, label, path;
  final bool warn;
}

class Metric {
  const Metric(this.key, this.label, this.value, this.warn);
  final String key, label;
  final int? value;
  final bool warn;

  Map<String, dynamic> toJson() => {'key': key, 'label': label, 'value': value, 'warn': warn};
  factory Metric.fromJson(Map<String, dynamic> j) =>
      Metric(j['key'] as String, j['label'] as String, (j['value'] as num?)?.toInt(), j['warn'] == true);
}

class Internship {
  const Internship(this.name, this.status);
  final String name, status;
}

class Dashboard {
  const Dashboard(this.metrics, this.internships, this.updatedAt, this.error, {this.extra = const {}});
  final List<Metric> metrics;
  final List<Internship> internships;
  final DateTime updatedAt;
  final String? error;
  final Map<String, dynamic> extra; // masalan attendance7 — widget diagrammasi uchun

  /// Native widgetlar (Android/iOS) bilan bir xil format
  String toWidgetJson() => jsonEncode({
        'metrics': metrics.map((m) => m.toJson()).toList(),
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'error': error,
        ...extra,
      });
}

class PageResult {
  const PageResult(this.raw, this.items, this.total, this.page, this.lastPage);
  final dynamic raw;
  final List<dynamic> items;
  final int? total;
  final int page;
  final int lastPage;

  bool get isList => raw is List || (raw is Map && raw['items'] is List);

  factory PageResult.from(dynamic d) {
    if (d is List) return PageResult(d, d, d.length, 1, 1);
    if (d is Map && d['items'] is List) {
      final items = d['items'] as List;
      return PageResult(d, items, (d['total'] as num?)?.toInt() ?? items.length, (d['page'] as num?)?.toInt() ?? 1,
          (d['lastPage'] as num?)?.toInt() ?? 1);
    }
    return PageResult(d, const [], null, 1, 1);
  }
}

/// Qiymatni qisqa matnga aylantirish (ichki obyektlarda nomini oladi)
String? displayValue(dynamic v) {
  if (v == null) return null;
  if (v is String) return v;
  if (v is num || v is bool) return '$v';
  if (v is Map) {
    for (final k in const ['name', 'title', 'nameUz', 'fullName', 'full_name', 'label', 'code']) {
      final x = v[k];
      if (x is String && x.isNotEmpty) return x;
    }
    return '{${v.length}}';
  }
  if (v is List) return '[${v.length}]';
  return '$v';
}

bool isScalarLike(dynamic v) => v == null || v is String || v is num || v is bool || (v is Map && displayValue(v)?.startsWith('{') == false);

/// Ro'yxatdagi kategoriyali maydon bo'yicha guruhlash
Map<String, int> groupBy(List<dynamic> items, String field) {
  final out = <String, int>{};
  for (final it in items) {
    if (it is! Map) continue;
    final v = displayValue(it[field]) ?? "Noma'lum";
    out[v] = (out[v] ?? 0) + 1;
  }
  final sorted = out.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return {for (final e in sorted) e.key: e.value};
}

/// Diagramma uchun mos kategoriyali maydonlarni avtomatik topish
List<String> categoricalFields(List<dynamic> items, {int max = 4}) {
  final maps = items.whereType<Map>().toList();
  if (maps.length < 3) return const [];
  final keys = <String>{for (final m in maps.take(20)) ...m.keys.map((k) => '$k')};
  const skip = {'id', 'name', 'title', 'fullName', 'full_name', 'description', 'comment', 'hemisId', 'phone', 'email', 'address'};
  final scored = <MapEntry<String, int>>[];
  for (final k in keys) {
    if (skip.contains(k) || k.toLowerCase().endsWith('id') || k.toLowerCase().contains('date') ||
        k.toLowerCase().endsWith('at') || k.toLowerCase().contains('time') || k.toLowerCase().contains('url')) {
      continue;
    }
    final vals = <String>{};
    var ok = true;
    for (final m in maps) {
      final v = m[k];
      if (v is List || (v is Map && displayValue(v)!.startsWith('{'))) { ok = false; break; }
      final d = displayValue(v);
      if (d != null && d.length > 60) { ok = false; break; }
      vals.add(d ?? '');
      if (vals.length > 12) { ok = false; break; }
    }
    if (ok && vals.length >= 2) {
      final pri = k == 'status' ? 0 : (k.toLowerCase().contains('status') || k.toLowerCase().contains('level') ? 1 : 2);
      scored.add(MapEntry(k, pri));
    }
  }
  scored.sort((a, b) => a.value.compareTo(b.value));
  return scored.take(max).map((e) => e.key).toList();
}
