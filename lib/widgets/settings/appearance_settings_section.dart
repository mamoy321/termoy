import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../../providers/theme_provider.dart';
import '../../services/settings/theme_settings.dart';
import '../../theme/theme.dart';
import '../ui/app_card.dart';
import '../ui/app_divider.dart';
import '../ui/section_header.dart';
import '../ui/segmented_switch.dart';
import '../ui/settings_tile.dart';

/// Appearance section: theme mode (system/light/dark), accent colour
/// (Coral/Cobalt), and frosted glass blur toggle.
class AppearanceSettingsSection extends ConsumerWidget {
  const AppearanceSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final themeModeLabels = {
      AppThemeMode.system: t.settings.themeModeSystem,
      AppThemeMode.light: t.settings.themeModeLight,
      AppThemeMode.dark: t.settings.themeModeDark,
    };
    final accentLabels = {
      AppAccent.coral: 'Coral',
      AppAccent.cobalt: 'Cobalt',
    };
    final mode = ref.watch(themeModeProvider);
    final accent = ref.watch(themeAccentProvider);
    final glassEnabled = ref.watch(glassEffectProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(t.settings.appearance),
        const SizedBox(height: AppTheme.space10),
        AppCard(
          padding: const EdgeInsets.all(AppTheme.space14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.settings.themeMode,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: AppTheme.space10),
              SegmentedSwitch<AppThemeMode>(
                segments: [
                  for (final entry in themeModeLabels.entries)
                    SwitchSegment(value: entry.key, label: entry.value),
                ],
                selected: mode,
                onChanged: (v) =>
                    ref.read(themeModeProvider.notifier).setMode(v),
              ),
              const SizedBox(height: AppTheme.space14),
              const AppDivider(),
              const SizedBox(height: AppTheme.space14),
              Text(
                'Accent colour',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: AppTheme.space10),
              SegmentedSwitch<AppAccent>(
                segments: [
                  for (final entry in accentLabels.entries)
                    SwitchSegment(value: entry.key, label: entry.value),
                ],
                selected: accent,
                onChanged: (v) =>
                    ref.read(themeAccentProvider.notifier).setAccent(v),
              ),
              const SizedBox(height: AppTheme.space14),
              const AppDivider(),
              const SizedBox(height: AppTheme.space6),
              SettingsTile(
                title: 'Frosted glass',
                subtitle: 'Translucent blur on navigation and overlay surfaces',
                contentPadding: EdgeInsets.zero,
                trailingWidget: Switch(
                  value: glassEnabled,
                  onChanged: (v) =>
                      ref.read(glassEffectProvider.notifier).setEnabled(v),
                ),
                onTap: () => ref
                    .read(glassEffectProvider.notifier)
                    .setEnabled(!glassEnabled),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
