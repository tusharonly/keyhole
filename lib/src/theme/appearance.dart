import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accent colours the user can pick. Each seeds the whole Material 3 colour
/// scheme, so one choice recolours every screen.
enum AppAccent {
  blue('Blue', Color(0xFF2E5BFF)),
  violet('Violet', Color(0xFF6B3FD6)),
  teal('Teal', Color(0xFF00A19C)),
  green('Green', Color(0xFF1E8E4E)),
  yellow('Yellow', Color(0xFFFFD400)),
  orange('Orange', Color(0xFFFF8000)),
  red('Red', Color(0xFFE5342B)),
  slate('Slate', Color(0xFF5F6672));

  const AppAccent(this.label, this.seed);

  final String label;
  final Color seed;
}

/// Theme mode and accent, saved on the device so they survive restarts.
abstract final class Appearance {
  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(
    ThemeMode.system,
  );
  static final ValueNotifier<AppAccent> accent = ValueNotifier<AppAccent>(
    AppAccent.blue,
  );

  static const String _modeKey = 'theme_mode';
  static const String _accentKey = 'theme_accent';

  static Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    mode.value =
        ThemeMode.values.asNameMap()[prefs.getString(_modeKey)] ??
        ThemeMode.system;
    accent.value =
        AppAccent.values.asNameMap()[prefs.getString(_accentKey)] ??
        AppAccent.blue;
  }

  static Future<void> setMode(ThemeMode value) async {
    mode.value = value;
    await (await SharedPreferences.getInstance()).setString(
      _modeKey,
      value.name,
    );
  }

  static Future<void> setAccent(AppAccent value) async {
    accent.value = value;
    await (await SharedPreferences.getInstance()).setString(
      _accentKey,
      value.name,
    );
  }
}
