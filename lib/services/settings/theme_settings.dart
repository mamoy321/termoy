import 'package:material_ui/material_ui.dart';

import 'setting.dart';

const kThemeModePrefsKey = 'theme_mode';
const kThemeAccentPrefsKey = 'theme_accent';
const kGlassEffectPrefsKey = 'glass_effect';

/// Which of the two palettes the interface uses, or a deferral to Android's
/// own light/dark setting - the default, so the app matches the rest of the
/// phone until someone says otherwise.
enum AppThemeMode {
  system(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark);

  const AppThemeMode(this.themeMode);

  final ThemeMode themeMode;
}

/// Accent colour choices for the interface.
enum AppAccent {
  coral,
  cobalt,
}

/// Read before `runApp`, so a light-theme user never sees a dark first frame.
final Setting<AppThemeMode> themeModeSetting = Setting.option(
  kThemeModePrefsKey,
  fallback: AppThemeMode.system,
  values: AppThemeMode.values,
);

/// Selected accent colour for the interface.
final Setting<AppAccent> themeAccentSetting = Setting.option(
  kThemeAccentPrefsKey,
  fallback: AppAccent.coral,
  values: AppAccent.values,
);

/// Whether frosted glass blur is enabled on chrome surfaces.
final Setting<bool> glassEffectSetting = Setting.boolean(
  kGlassEffectPrefsKey,
  fallback: true,
);
