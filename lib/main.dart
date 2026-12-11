import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'api.dart';
import 'dashboard_view.dart';
import 'explorer.dart';
import 'settings.dart';
import 'stats.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  appSettings = await Settings.load();

  if (isDesktop) {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      title: 'Amaliyot',
      size: const Size(460, 760),
      minimumSize: const Size(340, 420),
      alwaysOnTop: appSettings.alwaysOnTop,
      titleBarStyle: TitleBarStyle.hidden,
      backgroundColor: Colors.transparent,
    );
    windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setAlignment(Alignment.topRight);
      await windowManager.show();
    });
  }

  runApp(const AmaliyotApp());
}

class AmaliyotApp extends StatelessWidget {
  const AmaliyotApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Amaliyot',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomePage(),
    );
  }
}

enum _Tab { stats, data, settings }

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Stats? _stats;
  String? _error;
  bool _loading = false;
  Timer? _timer;
  late _Tab _tab = appSettings.token.isEmpty ? _Tab.settings : _Tab.stats;

  Settings get s => appSettings;

  @override
  void initState() {
    super.initState();
    _schedule();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(minutes: s.intervalMin.clamp(1, 120)), (_) => _refresh());
  }

  Future<void> _refresh() async {
    if (s.token.isEmpty || _loading) return;
    setState(() => _loading = true);
    try {
      final st = await StatsService.load(AmaliyotApi(s.token));
      if (!mounted) return;
      setState(() {
        _error = st.error;
        if (st.error == null || _stats == null) _stats = st;
      });
      if (st.error == null) await Settings.pushToHomeWidget(st.toWidgetDashboard());
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _stats?.updatedAt;
    String two(int n) => n.toString().padLeft(2, '0');

    return AppFrame(
      bottom: isMobile
          ? NavigationBar(
              height: 64,
              backgroundColor: kSurface,
              indicatorColor: kAccent.withValues(alpha: .2),
              selectedIndex: _tab.index,
              onDestinationSelected: (i) => setState(() => _tab = _Tab.values[i]),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: 'Statistika'),
                NavigationDestination(icon: Icon(Icons.storage_outlined), selectedIcon: Icon(Icons.storage_rounded), label: "Ma'lumotlar"),
                NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune_rounded), label: 'Sozlamalar'),
              ],
            )
          : null,
      child: Column(children: [
        TopBar(
          title: Row(children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _loading ? kAmber : kAccent,
                boxShadow: [BoxShadow(color: (_loading ? kAmber : kAccent).withValues(alpha: .6), blurRadius: 8)],
              ),
            ),
            const SizedBox(width: 8),
            const Text('Amaliyot'),
          ]),
          subtitle: Text(t == null ? 'amaliyot.uznpu.uz' : 'Yangilandi ${two(t.hour)}:${two(t.minute)}'),
          actions: [
            iconBtn(Icons.refresh_rounded, 'Yangilash', _refresh),
            if (isDesktop)
              iconBtn(s.alwaysOnTop ? Icons.push_pin : Icons.push_pin_outlined, 'Doim ustida', () async {
                final v = !s.alwaysOnTop;
                await s.setAlwaysOnTop(v);
                await windowManager.setAlwaysOnTop(v);
                setState(() {});
              }, color: s.alwaysOnTop ? kAccent : null),
            if (isDesktop) iconBtn(Icons.remove_rounded, "Yig'ish", () => windowManager.minimize()),
          ],
        ),
        if (!isMobile) _TabBar(current: _tab, onChanged: (v) => setState(() => _tab = v)),
        if (_loading && _stats == null) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: switch (_tab) {
            _Tab.stats => DashboardView(stats: _stats, error: _error, onRefresh: _refresh),
            _Tab.data => s.token.isEmpty ? const _NeedToken() : const ExplorerView(),
            _Tab.settings => _SettingsView(
                settings: s,
                onSaved: () {
                  setState(() => _tab = _Tab.stats);
                  _schedule();
                  _refresh();
                },
              ),
          },
        ),
      ]),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.current, required this.onChanged});
  final _Tab current;
  final ValueChanged<_Tab> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(_Tab t, IconData i, String label) {
      final on = t == current;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => onChanged(t),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: on ? kAccent.withValues(alpha: .16) : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(i, size: 16, color: on ? kAccent : kMuted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600, color: on ? kText : kMuted)),
              ),
            ]),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: kLine)),
      child: Row(children: [
        tab(_Tab.stats, Icons.insights_rounded, 'Statistika'),
        tab(_Tab.data, Icons.storage_rounded, "Ma'lumotlar"),
        tab(_Tab.settings, Icons.tune_rounded, 'Sozlamalar'),
      ]),
    );
  }
}

class _NeedToken extends StatelessWidget {
  const _NeedToken();
  @override
  Widget build(BuildContext context) => const Center(
        child: Text('Avval Sozlamalarda API tokenni kiriting', style: TextStyle(color: kMuted)),
      );
}

class _SettingsView extends StatefulWidget {
  const _SettingsView({required this.settings, required this.onSaved});
  final Settings settings;
  final VoidCallback onSaved;

  @override
  State<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<_SettingsView> {
  final _token = TextEditingController();
  late final _interval = TextEditingController(text: '${widget.settings.intervalMin}');
  bool _obscure = true;

  @override
  void dispose() {
    _token.dispose();
    _interval.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.settings.token;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextField(
          controller: _token,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'API token (Bearer)',
            helperText: saved.isEmpty
                ? 'Token hali kiritilmagan'
                : "Saqlangan: ••••${saved.length > 4 ? saved.substring(saved.length - 4) : ''} — o'zgartirmaslik uchun bo'sh qoldiring",
            helperMaxLines: 2,
            suffixIcon: IconButton(
              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _interval,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: "Yangilash oralig'i (daqiqa)"),
        ),
        if (isMobile)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              "Bosh ekran widgeti: ekranni uzoq bosing → Vidjetlar → Amaliyot.",
              style: TextStyle(color: kMuted, fontSize: 12),
            ),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () async {
            final t = _token.text.trim();
            if (t.isNotEmpty) await widget.settings.setToken(t);
            await widget.settings.setIntervalMin(int.tryParse(_interval.text) ?? 5);
            widget.onSaved();
          },
          child: const Text('Saqlash'),
        ),
      ],
    );
  }
}
