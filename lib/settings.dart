import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);
bool get isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// iOS App Group — Runner va AmaliyotWidget target'larida bir xil bo'lishi shart
const appGroupId = 'group.uz.npuu.amaliyot';
const androidWidget = 'uz.npuu.amaliyot_wdg.AmaliyotWidgetProvider';
const iosWidget = 'AmaliyotWidget';

/// Ilova bo'ylab umumiy sozlamalar (main() da o'rnatiladi)
late Settings appSettings;
AmaliyotApi get api => AmaliyotApi(appSettings.token);

class Settings {
  Settings._(this._p);
  final SharedPreferences _p;

  static Future<Settings> load() async {
    if (isMobile) await HomeWidget.setAppGroupId(appGroupId);
    return Settings._(await SharedPreferences.getInstance());
  }

  String get token => _p.getString('token') ?? '';
  int get intervalMin => _p.getInt('intervalMin') ?? 5;
  bool get alwaysOnTop => _p.getBool('alwaysOnTop') ?? true;

  Future<void> setToken(String v) async {
    await _p.setString('token', v);
    // Native widget fonda o'zi yangilashi uchun tokenni ham ulashamiz
    if (isMobile) await HomeWidget.saveWidgetData<String>('token', v);
  }

  Future<void> setIntervalMin(int v) => _p.setInt('intervalMin', v);
  Future<void> setAlwaysOnTop(bool v) => _p.setBool('alwaysOnTop', v);

  /// Bosh ekran widgetini yangi ma'lumot bilan qayta chizish
  static Future<void> pushToHomeWidget(Dashboard d) async {
    if (!isMobile) return;
    await HomeWidget.saveWidgetData<String>('dashboard', d.toWidgetJson());
    await HomeWidget.updateWidget(qualifiedAndroidName: androidWidget, iOSName: iosWidget);
  }
}
