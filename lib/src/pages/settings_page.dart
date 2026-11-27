import 'package:flutter/material.dart';
import 'package:material_shapes/material_shapes.dart';
import 'package:motor/motor.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:keyhole/src/providers/analysis_provider.dart';
import 'package:keyhole/src/theme/app_theme.dart';
import 'package:keyhole/src/theme/appearance.dart';
import 'package:keyhole/src/widgets/common.dart';
import 'package:keyhole/src/widgets/toggles.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const String _githubUrl = 'https://github.com/tusharonly/keyhole';

  final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  Future<void> _open(String url) async {
    bool opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!opened && mounted) showToast(context, "Couldn't open the link");
  }

  Future<void> _clearResults() async {
    final AnalysisProvider provider = context.read<AnalysisProvider>();
    if (provider.isAnalyzing) {
      showToast(context, 'A scan is running — try again when it finishes');
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Clear saved results?'),
        content: const Text(
          'Every app goes back to "not scanned". Use the refresh button on '
          'the home screen to scan again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (!(ok ?? false)) return;
    final bool cleared = await provider.clearResults();
    if (!mounted) return;
    showToast(
      context,
      cleared ? 'Saved results cleared' : 'A scan is running — try again later',
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          const SliverAppBar.large(title: Text('Settings')),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.paddingOf(context).bottom + 32,
            ),
            sliver: SliverList.list(
              children: <Widget>[
                const GroupLabel('Appearance'),
                Group(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('Theme', style: context.text.titleSmall),
                          const SizedBox(height: 12),
                          ValueListenableBuilder<ThemeMode>(
                            valueListenable: Appearance.mode,
                            builder:
                                (BuildContext context, ThemeMode mode, _) =>
                                    ConnectedButtonGroup<ThemeMode>(
                                      values: ThemeMode.values,
                                      labels: const <String>[
                                        'System',
                                        'Light',
                                        'Dark',
                                      ],
                                      icons: const <IconData>[
                                        Icons.brightness_auto_rounded,
                                        Icons.light_mode_rounded,
                                        Icons.dark_mode_rounded,
                                      ],
                                      selected: mode,
                                      onChanged: Appearance.setMode,
                                    ),
                          ),
                        ],
                      ),
                    ),
                    const _AccentPicker(),
                  ],
                ),
                const GroupLabel('Data'),
                Group(
                  children: <Widget>[
                    _Tile(
                      shape: MaterialShapes.cookie4Sided,
                      icon: Icons.delete_sweep_rounded,
                      title: 'Clear saved results',
                      subtitle: 'Forget every scan stored on this device',
                      onTap: _clearResults,
                    ),
                  ],
                ),
                const GroupLabel('Links'),
                Group(
                  children: <Widget>[
                    _Tile(
                      shape: MaterialShapes.clover4Leaf,
                      icon: Icons.code_rounded,
                      title: 'Source code',
                      subtitle: 'View on GitHub',
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => _open(_githubUrl),
                    ),
                    _Tile(
                      shape: MaterialShapes.gem,
                      icon: Icons.bug_report_rounded,
                      title: 'Report an issue',
                      subtitle: 'Found a bug? Let us know',
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => _open('$_githubUrl/issues'),
                    ),
                    _Tile(
                      shape: MaterialShapes.sunny,
                      icon: Icons.alternate_email_rounded,
                      title: 'Follow on 𝕏',
                      subtitle: '@tusharghige',
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => _open('https://x.com/tusharghige'),
                    ),
                    _Tile(
                      shape: MaterialShapes.flower,
                      icon: Icons.description_rounded,
                      title: 'Open-source licences',
                      subtitle: 'Libraries and fonts that power the app',
                      onTap: () async {
                        final PackageInfo info = await _info;
                        if (!context.mounted) return;
                        showLicensePage(
                          context: context,
                          applicationName: 'Keyhole',
                          applicationVersion: info.version,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Center(
                  child: Text(
                    'Made with ❤️ for security researchers',
                    style: context.text.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: FutureBuilder<PackageInfo>(
                    future: _info,
                    builder: (_, AsyncSnapshot<PackageInfo> s) => Text(
                      s.hasData
                          ? 'v${s.data!.version} (${s.data!.buildNumber})'
                          : ' ',
                      style: context.text.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.shape,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing = const Icon(Icons.chevron_right_rounded),
    this.onTap,
  });

  final RoundedPolygon shape;
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            ShapeBadge(
              shape: shape,
              color: cs.secondaryContainer,
              size: 44,
              child: Icon(icon, size: 22, color: cs.onSecondaryContainer),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: context.text.titleSmall),
                  Text(
                    subtitle,
                    style: context.text.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconTheme.merge(
              data: IconThemeData(color: cs.onSurfaceVariant, size: 20),
              child: trailing,
            ),
          ],
        ),
      ),
    );
  }
}

/// Accent colour swatches. The selected one springs into a sunny shape and
/// gets a check; the whole app recolours from it.
class _AccentPicker extends StatelessWidget {
  const _AccentPicker();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppAccent>(
      valueListenable: Appearance.accent,
      builder: (BuildContext context, AppAccent selected, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text('Colour', style: context.text.titleSmall),
                const Spacer(),
                Text(
                  selected.label,
                  style: context.text.labelLarge?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final AppAccent a in AppAccent.values)
                  _Swatch(
                    accent: a,
                    selected: a == selected,
                    onTap: () => Appearance.setAccent(a),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final AppAccent accent;
  final bool selected;
  final VoidCallback onTap;

  static final MaterialShapeBorder _idle = MaterialShapeBorder(
    shape: MaterialShapes.circle,
  );
  static final MaterialShapeBorder _picked = MaterialShapeBorder(
    shape: MaterialShapes.sunny,
  );

  @override
  Widget build(BuildContext context) {
    // Show each swatch in the tone it will actually use in this brightness.
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: accent.seed,
      brightness: Theme.of(context).brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: accent.label,
      child: PressScale(
        onTap: onTap,
        child: SingleMotionBuilder(
          motion: const MaterialSpringMotion.expressiveSpatialFast(),
          value: selected ? 1.0 : 0.0,
          builder: (BuildContext context, double t, _) {
            final double tc = t.clamp(0.0, 1.0);
            return SizedBox.square(
              dimension: 48,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: scheme.primary,
                  shape: _idle.lerpTo(_picked, tc) ?? _idle,
                ),
                child: Opacity(
                  opacity: tc,
                  child: Icon(
                    Icons.check_rounded,
                    color: scheme.onPrimary,
                    size: 22,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
