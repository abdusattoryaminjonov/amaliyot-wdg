import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'settings.dart';

const kBg = Color(0xFF0E131E);
const kSurface = Color(0xFF161D2B);
const kSurface2 = Color(0xFF1D2637);
const kLine = Color(0x1AFFFFFF);
const kText = Color(0xFFEEF2F8);
const kMuted = Color(0xFF8A97AD);
const kAccent = Color(0xFF3B82F6);
const kGreen = Color(0xFF10B981);
const kAmber = Color(0xFFF59E0B);
const kRed = Color(0xFFEF4444);
const kViolet = Color(0xFF8B5CF6);
const kCyan = Color(0xFF06B6D4);
const kPink = Color(0xFFEC4899);
const kLime = Color(0xFF84CC16);

const kPalette = [kAccent, kGreen, kAmber, kViolet, kCyan, kPink, kRed, kLime, Color(0xFF64748B)];

String fmtNum(num? v) {
  if (v == null) return '—';
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return b.toString();
}

String fmtPct(double v) => '${v < 10 ? v.toStringAsFixed(1) : v.toStringAsFixed(0)}%';

/// Holat qiymatlarini o'zbekchaga
String humanize(String s) {
  const map = {
    'ACTIVE': 'Faol', 'active': 'Faol',
    'COMPLETED': 'Yakunlangan', 'completed': 'Yakunlangan', 'FINISHED': 'Yakunlangan',
    'DRAFT': 'Qoralama', 'PENDING': 'Kutilmoqda', 'pending': 'Kutilmoqda',
    'APPROVED': 'Tasdiqlangan', 'approved': 'Tasdiqlangan',
    'REJECTED': 'Rad etilgan', 'rejected': 'Rad etilgan',
    'SUBMITTED': 'Topshirilgan', 'submitted': 'Topshirilgan',
    'CHECKED': 'Tekshirilgan', 'REVIEWED': 'Ko\'rib chiqilgan',
    'CANCELLED': 'Bekor qilingan', 'PLANNED': 'Rejalashtirilgan',
    'HIGH': 'Yuqori', 'MEDIUM': "O'rta", 'LOW': 'Past',
    'true': 'Ha', 'false': "Yo'q",
  };
  return map[s] ?? s;
}

ThemeData buildTheme() => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: kBg,
      colorScheme: ColorScheme.fromSeed(seedColor: kAccent, brightness: Brightness.dark, surface: kSurface),
      dividerColor: kLine,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: kSurface,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kLine)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kLine)),
      ),
    );

/// Desktopda ramkasiz yumaloq oyna, mobil qurilmada oddiy SafeArea
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.child, this.bottom});
  final Widget child;
  final Widget? bottom; // telefonda pastki navigatsiya

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : kBg,
      bottomNavigationBar: bottom,
      body: isDesktop
          ? Container(
              decoration: BoxDecoration(
                color: kBg.withValues(alpha: 0.97),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kLine),
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            )
          : SafeArea(bottom: bottom == null, child: child),
    );
  }
}

/// Sarlavha qatori: desktopda oynani surish uchun ushlanadi; macOS'da svetofor tugmalari uchun joy qoldiriladi
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.leading, this.actions = const [], this.subtitle});
  final Widget title;
  final Widget? leading;
  final Widget? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final macPad = isDesktop && Platform.isMacOS ? 64.0 : 0.0;
    final row = Container(
      height: 52,
      padding: EdgeInsets.fromLTRB(12 + macPad, 0, 6, 0),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kLine))),
      child: Row(children: [
        if (leading != null) leading!,
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: title,
              ),
              if (subtitle != null)
                DefaultTextStyle.merge(
                  style: const TextStyle(color: kMuted, fontSize: 11),
                  maxLines: 1,
                  child: subtitle!,
                ),
            ],
          ),
        ),
        ...actions,
      ]),
    );
    return isDesktop ? DragToMoveArea(child: row) : row;
  }
}

Widget iconBtn(IconData i, String tip, VoidCallback? f, {Color? color}) => IconButton(
      icon: Icon(i, size: 18, color: color ?? kMuted),
      tooltip: tip,
      onPressed: f,
      visualDensity: VisualDensity.compact,
    );

/// Kenglikka qarab ustunlarga bo'luvchi oddiy grid (balandligi kontentga mos)
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, required this.minItemWidth, this.spacing = 10});
  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = (c.maxWidth / minItemWidth).floor().clamp(1, 6);
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += cols) {
        final cells = <Widget>[];
        for (var j = 0; j < cols; j++) {
          if (j > 0) cells.add(SizedBox(width: spacing));
          cells.add(Expanded(child: i + j < children.length ? children[i + j] : const SizedBox()));
        }
        if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
        rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells));
      }
      return Column(children: rows);
    });
  }
}
