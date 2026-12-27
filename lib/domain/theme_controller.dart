import 'package:flutter/foundation.dart';

import '../core/prefs.dart';

/// Light / dark theme preference, persisted in SharedPreferences (port of `ThemeController`).
class ThemeController extends ChangeNotifier {
  static const int themeLight = AppPrefs.themeLight;
  static const int themeDark = AppPrefs.themeDark;

  int get theme => AppPrefs.isLoaded ? AppPrefs.instance.theme : themeLight;

  bool get isDark => theme == themeDark;

  void setTheme(int value) {
    if (!AppPrefs.isLoaded) return;
    AppPrefs.instance.theme = value;
    notifyListeners();
  }

  void toggle() => setTheme(isDark ? themeLight : themeDark);
}
