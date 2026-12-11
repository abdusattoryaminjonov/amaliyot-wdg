import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'charts.dart';
import 'endpoints.dart';
import 'settings.dart';
import 'theme.dart';

String prettyKey(String k) {
  final s = k.replaceAll('_', ' ').replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

final _countCache = <String, int?>{};

// ───────────────────────── Endpointlar ro'yxati ─────────────────────────

class ExplorerView extends StatefulWidget {
  const ExplorerView({super.key});
  @override
  State<ExplorerView> createState() => _ExplorerViewState();
}

class _ExplorerViewState extends State<ExplorerView> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = endpoints.where((e) => q.isEmpty || e.label.toLowerCase().contains(q) || e.path.contains(q)).toList();
    final groups = <String, List<EndpointDef>>{};
    for (final e in list) {
      (groups[e.group] ??= []).add(e);
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 18), hintText: "Bo'lim qidirish…"),
          onChanged: (v) => setState(() => _q = v),
        ),
        for (final g in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 0, 8),
            child: Text(g.key.toUpperCase(),
                style: const TextStyle(color: kMuted, fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w700)),
          ),
          ResponsiveGrid(
            minItemWidth: 250,
            spacing: 8,
            children: [for (final e in g.value) _EndpointTile(e)],
          ),
        ],
      ],
    );
  }
}

class _EndpointTile extends StatefulWidget {
  const _EndpointTile(this.e);
  final EndpointDef e;
  @override
  State<_EndpointTile> createState() => _EndpointTileState();
}

class _EndpointTileState extends State<_EndpointTile> {
  @override
  void initState() {
    super.initState();
    if (!_countCache.containsKey(widget.e.path) && widget.e.path != '/meta' && widget.e.path != '/hierarchy') {
      api.count(widget.e.path).then((v) {
        _countCache[widget.e.path] = v;
        if (mounted) setState(() {});
      }).catchError((_) {
        _countCache[widget.e.path] = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    final c = kPalette[endpoints.indexOf(e) % kPalette.length];
    final n = _countCache[e.path];
    return Material(
      color: kSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EndpointPage(endpoint: e))),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kLine)),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: c.withValues(alpha: .15), borderRadius: BorderRadius.circular(9)),
              child: Icon(e.icon, size: 18, color: c),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Text(e.path, style: const TextStyle(color: kMuted, fontSize: 10.5, fontFamily: 'monospace')),
              ]),
            ),
            if (n != null)
              Text(fmtNum(n), style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13)),
            const Icon(Icons.chevron_right, color: kMuted, size: 18),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── Bitta endpoint sahifasi ─────────────────────────

class EndpointPage extends StatefulWidget {
  const EndpointPage({super.key, required this.endpoint, this.path, this.title});
  final EndpointDef endpoint;
  final String? path; // ichki endpointlar uchun (masalan /students/5/attendance)
  final String? title;

  @override
  State<EndpointPage> createState() => _EndpointPageState();
}

class _EndpointPageState extends State<EndpointPage> {
  static const _pageSize = 50;
  final _searchCtl = TextEditingController();
  Timer? _debounce;
  int _page = 1;
  String _search = '';
  PageResult? _res;
  String? _err;
  bool _loading = false;
  bool _table = false;
  bool _raw = false;
  Map<String, Map<String, int>> _dist = const {};
  int _distSample = 0;

  String get path => widget.path ?? widget.endpoint.path;
  bool get searchable => widget.path == null && widget.endpoint.searchable;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _load({bool resetDist = false}) async {
    setState(() {
      _loading = true;
      _err = null;
      if (resetDist) _dist = const {};
    });
    try {
      final r = await api.page(path, page: _page, pageSize: _pageSize, search: searchable ? _search : null);
      if (!mounted) return;
      setState(() => _res = r);
      if (r.isList && _dist.isEmpty) _loadDistribution(r);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Avtomatik taqsimot diagrammalari uchun kattaroq namuna
  Future<void> _loadDistribution(PageResult first) async {
    var items = first.items;
    if ((first.total ?? 0) > items.length) {
      try {
        items = (await api.page(path, pageSize: 200, search: searchable ? _search : null)).items;
      } catch (_) {}
    }
    final fields = categoricalFields(items, max: 4);
    if (!mounted) return;
    setState(() {
      _distSample = items.length;
      _dist = {for (final f in fields) f: groupBy(items, f)};
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _res;
    return AppFrame(
      child: Column(children: [
        TopBar(
          leading: iconBtn(Icons.arrow_back_rounded, 'Orqaga', () => Navigator.of(context).pop()),
          title: Row(children: [
            Icon(widget.endpoint.icon, size: 16, color: kAccent),
            const SizedBox(width: 6),
            Flexible(child: Text(widget.title ?? widget.endpoint.label)),
          ]),
          subtitle: Text(path),
          actions: [
            if (r != null && r.isList)
              iconBtn(_table ? Icons.view_agenda_rounded : Icons.table_chart_rounded,
                  _table ? "Kartalar ko'rinishi" : "Jadval ko'rinishi", () => setState(() => _table = !_table)),
            if (r != null && !r.isList)
              iconBtn(Icons.data_object_rounded, 'JSON', () => setState(() => _raw = !_raw),
                  color: _raw ? kAccent : null),
            iconBtn(Icons.refresh_rounded, 'Yangilash', () => _load(resetDist: true)),
          ],
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: _body(r)),
      ]),
    );
  }

  Widget _body(PageResult? r) {
    if (_err != null && r == null) return _ErrorView(_err!, onRetry: _load);
    if (r == null) return const Center(child: CircularProgressIndicator());
    if (!r.isList) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        _raw ? RawJson(r.raw) : JsonObjectView(data: r.raw, basePath: path),
      ]);
    }

    final total = r.total ?? r.items.length;
    final distCards = <Widget>[
      for (final e in _dist.entries)
        ChartCard(
          title: prettyKey(e.key),
          subtitle: total > _distSample ? "${fmtNum(_distSample)} ta namuna bo'yicha" : null,
          icon: Icons.pie_chart_rounded,
          color: kPalette[_dist.keys.toList().indexOf(e.key) % kPalette.length],
          child: e.value.length <= 6 ? DonutChart(data: e.value, height: 140) : DistributionBars(data: e.value),
        ),
    ];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (searchable) ...[
          TextField(
            controller: _searchCtl,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: 'Qidirish…',
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _searchCtl.clear();
                        _onSearch('');
                      }),
            ),
            onChanged: _onSearch,
          ),
          const SizedBox(height: 10),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: [
          _StatChip(Icons.dataset_rounded, 'Jami', fmtNum(total), kAccent),
          _StatChip(Icons.layers_rounded, 'Sahifa', '${r.page} / ${r.lastPage}', kViolet),
          _StatChip(Icons.visibility_rounded, "Ko'rsatilgan", fmtNum(r.items.length), kCyan),
        ]),
        if (distCards.isNotEmpty) ...[
          const SizedBox(height: 12),
          ResponsiveGrid(minItemWidth: 320, children: distCards),
        ],
        const SizedBox(height: 12),
        if (r.items.isEmpty)
          const Padding(padding: EdgeInsets.all(30), child: Center(child: Text("Ma'lumot topilmadi", style: TextStyle(color: kMuted))))
        else if (_table)
          DataGrid(items: r.items, onTap: _openItem)
        else
          for (final it in r.items) _ItemCard(item: it, onTap: () => _openItem(it)),
        if (r.lastPage > 1)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filledTonal(
                icon: const Icon(Icons.chevron_left),
                onPressed: _page > 1 && !_loading ? () { _page--; _load(); } : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text('${r.page} / ${r.lastPage}', style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              IconButton.filledTonal(
                icon: const Icon(Icons.chevron_right),
                onPressed: _page < r.lastPage && !_loading ? () { _page++; _load(); } : null,
              ),
            ]),
          ),
      ],
    );
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _search = v.trim();
      _page = 1;
      _load(resetDist: true);
    });
    setState(() {});
  }

  void _openItem(dynamic it) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ItemDetailPage(item: it, endpoint: widget.path == null ? widget.endpoint : null, basePath: path),
    ));
  }
}

// ───────────────────────── Element tafsiloti ─────────────────────────

class ItemDetailPage extends StatefulWidget {
  const ItemDetailPage({super.key, required this.item, this.endpoint, required this.basePath, this.title});
  final dynamic item;
  final EndpointDef? endpoint; // detail va ichki endpointlar shu orqali
  final String basePath;
  final String? title;

  @override
  State<ItemDetailPage> createState() => _ItemDetailPageState();
}

class _ItemDetailPageState extends State<ItemDetailPage> {
  dynamic _data;
  bool _loading = false;
  bool _raw = false;
  String? _err;

  dynamic get id => widget.item is Map ? (widget.item as Map)['id'] : null;

  @override
  void initState() {
    super.initState();
    _data = widget.item;
    if (widget.endpoint?.detail == true && id != null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await api.get('${widget.endpoint!.path}/$id');
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ep = widget.endpoint;
    return AppFrame(
      child: Column(children: [
        TopBar(
          leading: iconBtn(Icons.arrow_back_rounded, 'Orqaga', () => Navigator.of(context).pop()),
          title: Text(widget.title ?? AmaliyotApi.nameOf(_data)),
          subtitle: Text(id != null ? '${widget.basePath}/$id' : widget.basePath),
          actions: [
            iconBtn(Icons.copy_rounded, 'JSON nusxalash', () {
              Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(_data)));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nusxalandi')));
            }),
            iconBtn(Icons.data_object_rounded, 'JSON', () => setState(() => _raw = !_raw), color: _raw ? kAccent : null),
          ],
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(12), children: [
            if (_err != null)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_err!, style: const TextStyle(color: kRed, fontSize: 12))),
            if (ep != null && ep.subs.isNotEmpty && id != null) ...[
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in ep.subs)
                  ActionChip(
                    avatar: Icon(s.icon, size: 16, color: kAccent),
                    label: Text(s.label),
                    backgroundColor: kSurface,
                    side: const BorderSide(color: kLine),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => EndpointPage(
                        endpoint: EndpointDef('${ep.path}/$id/${s.suffix}', s.label, s.icon, ''),
                        path: '${ep.path}/$id/${s.suffix}',
                        title: '${s.label} · ${AmaliyotApi.nameOf(_data)}',
                      ),
                    )),
                  ),
              ]),
              const SizedBox(height: 12),
            ],
            _raw ? RawJson(_data) : JsonObjectView(data: _data, basePath: widget.basePath),
          ]),
        ),
      ]),
    );
  }
}

// ───────────────────────── Umumiy JSON ko'rinishi ─────────────────────────

/// Har qanday javobni chiroyli ko'rsatadi: sonlar — statistik kartalar,
/// matnlar — jadval, ichki ro'yxatlar — ochiladigan bo'limlar.
class JsonObjectView extends StatelessWidget {
  const JsonObjectView({super.key, required this.data, required this.basePath, this.depth = 0});
  final dynamic data;
  final String basePath;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d is List) return _listSection(context, null, d);
    if (d is! Map) return SelectableText('$d');

    final numbers = <MapEntry<String, num>>[];
    final scalars = <MapEntry<String, String>>[];
    final nested = <MapEntry<String, dynamic>>[];
    d.forEach((k, v) {
      final key = '$k';
      if (v is num && !key.toLowerCase().endsWith('id') && key != 'id') {
        numbers.add(MapEntry(key, v));
      } else if (v is Map && !(displayValue(v) ?? '{').startsWith('{') && v.length <= 3) {
        scalars.add(MapEntry(key, displayValue(v)!));
      } else if (v is Map || v is List) {
        nested.add(MapEntry(key, v));
      } else {
        scalars.add(MapEntry(key, v == null ? '—' : humanize('$v')));
      }
    });

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (numbers.isNotEmpty) ...[
        ResponsiveGrid(minItemWidth: 140, spacing: 8, children: [
          for (var i = 0; i < numbers.length; i++)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border(left: BorderSide(color: kPalette[i % kPalette.length], width: 3)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(numbers[i].value is int ? fmtNum(numbers[i].value) : numbers[i].value.toStringAsFixed(2),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(prettyKey(numbers[i].key),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kMuted, fontSize: 11)),
              ]),
            ),
        ]),
        const SizedBox(height: 10),
      ],
      if (scalars.isNotEmpty)
        Container(
          decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kLine)),
          child: Column(children: [
            for (var i = 0; i < scalars.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: kLine))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 150,
                    child: Text(prettyKey(scalars[i].key), style: const TextStyle(color: kMuted, fontSize: 12)),
                  ),
                  Expanded(child: SelectableText(scalars[i].value, style: const TextStyle(fontSize: 12.5))),
                ]),
              ),
          ]),
        ),
      for (final n in nested) ...[
        const SizedBox(height: 10),
        n.value is List
            ? _listSection(context, n.key, n.value as List)
            : _mapSection(context, n.key, n.value as Map),
      ],
    ]);
  }

  Widget _mapSection(BuildContext context, String key, Map m) => _Section(
        title: prettyKey(key),
        badge: '${m.length}',
        initiallyExpanded: depth < 1,
        child: JsonObjectView(data: m, basePath: basePath, depth: depth + 1),
      );

  Widget _listSection(BuildContext context, String? key, List l) {
    final maps = l.whereType<Map>().toList();
    final dist = <String, Map<String, int>>{};
    for (final f in categoricalFields(l, max: 2)) {
      dist[f] = groupBy(l, f);
    }
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (dist.isNotEmpty) ...[
        ResponsiveGrid(minItemWidth: 300, children: [
          for (final e in dist.entries)
            ChartCard(
              title: prettyKey(e.key),
              icon: Icons.pie_chart_rounded,
              child: e.value.length <= 6 ? DonutChart(data: e.value, height: 130) : DistributionBars(data: e.value),
            ),
        ]),
        const SizedBox(height: 8),
      ],
      if (maps.length == l.length && maps.isNotEmpty)
        for (final it in maps.take(100))
          _ItemCard(
            item: it,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ItemDetailPage(item: it, basePath: '$basePath${key == null ? '' : ' › $key'}'),
            )),
          )
      else
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final v in l.take(200))
            v is Map || v is List
                ? JsonObjectView(data: v, basePath: basePath, depth: depth + 1)
                : Chip(label: Text(displayValue(v) ?? '—', style: const TextStyle(fontSize: 11.5)), visualDensity: VisualDensity.compact),
        ]),
      if (l.length > 100 && maps.length == l.length)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text("… yana ${l.length - 100} ta", style: const TextStyle(color: kMuted, fontSize: 12)),
        ),
    ]);
    if (key == null) return content;
    return _Section(title: prettyKey(key), badge: '${l.length}', initiallyExpanded: depth < 1 && l.length <= 30, child: content);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.badge, required this.child, this.initiallyExpanded = false});
  final String title, badge;
  final Widget child;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kLine)),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          title: Row(children: [
            Flexible(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: kAccent.withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
              child: Text(badge, style: const TextStyle(color: kAccent, fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ]),
          children: [child],
        ),
      ),
    );
  }
}

// ───────────────────────── Kichik komponentlar ─────────────────────────

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onTap});
  final dynamic item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = item is Map ? item as Map : const {};
    const skip = {'id', 'name', 'title', 'nameUz', 'fullName', 'full_name'};
    final chips = <MapEntry<String, String>>[];
    for (final e in m.entries) {
      if (skip.contains('${e.key}') || e.value == null || e.value is List) continue;
      final v = displayValue(e.value);
      if (v == null || v.startsWith('{') || v.isEmpty || v.length > 48) continue;
      chips.add(MapEntry('${e.key}', humanize(v)));
      if (chips.length == 4) break;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: kSurface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: kLine)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(AmaliyotApi.nameOf(item),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(chips.map((c) => '${prettyKey(c.key)}: ${c.value}').join('  ·  '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kMuted, fontSize: 11)),
                  ],
                ]),
              ),
              if (m['id'] != null) Text('#${m['id']}', style: const TextStyle(color: kMuted, fontSize: 11)),
              const Icon(Icons.chevron_right, size: 18, color: kMuted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Jadval ko'rinishi
class DataGrid extends StatelessWidget {
  const DataGrid({super.key, required this.items, required this.onTap});
  final List<dynamic> items;
  final void Function(dynamic) onTap;

  @override
  Widget build(BuildContext context) {
    final maps = items.whereType<Map>().toList();
    final cols = <String>[];
    for (final m in maps.take(10)) {
      for (final e in m.entries) {
        final k = '${e.key}';
        if (cols.length >= 9 || cols.contains(k) || e.value is List) continue;
        if (e.value is Map && (displayValue(e.value) ?? '{').startsWith('{')) continue;
        cols.add(k);
      }
    }
    return Container(
      decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kLine)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          headingRowHeight: 36,
          dataRowMinHeight: 34,
          dataRowMaxHeight: 40,
          columnSpacing: 18,
          headingTextStyle: const TextStyle(color: kMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
          dataTextStyle: const TextStyle(fontSize: 12, color: kText),
          columns: [for (final c in cols) DataColumn(label: Text(prettyKey(c)))],
          rows: [
            for (final m in maps)
              DataRow(
                onSelectChanged: (_) => onTap(m),
                cells: [
                  for (final c in cols)
                    DataCell(ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(humanize(displayValue(m[c]) ?? '—'), maxLines: 1, overflow: TextOverflow.ellipsis),
                    )),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class RawJson extends StatelessWidget {
  const RawJson(this.data, {super.key});
  final dynamic data;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kLine)),
        child: SelectableText(
          const JsonEncoder.withIndent('  ').convert(data),
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.4),
        ),
      );
}

class _StatChip extends StatelessWidget {
  const _StatChip(this.icon, this.label, this.value, this.color);
  final IconData icon;
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text('$label: ', style: const TextStyle(color: kMuted, fontSize: 12)),
          Text(value, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView(this.msg, {required this.onRetry});
  final String msg;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded, color: kRed, size: 36),
          const SizedBox(height: 8),
          Text(msg, style: const TextStyle(color: kRed)),
          const SizedBox(height: 10),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Qayta urinish')),
        ]),
      );
}
