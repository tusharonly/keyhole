import 'dart:typed_data';

import 'package:device_packages/device_packages.dart';
import 'package:flutter/material.dart';
import 'package:material_shapes/material_shapes.dart';
import 'package:provider/provider.dart';
import 'package:keyhole/src/pages/app_detail_page.dart';
import 'package:keyhole/src/providers/analysis_provider.dart';
import 'package:keyhole/src/theme/app_theme.dart';
import 'package:keyhole/src/widgets/common.dart';

void openAppDetail(BuildContext context, PackageInfo package) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => AppDetailPage(package: package)),
  );
}

/// One app in the list. [index] and [count] shape its corners so a run of
/// tiles reads as one grouped block.
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.package,
    required this.index,
    required this.count,
  });

  final PackageInfo package;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final String id = package.key;
    return Selector<AnalysisProvider, (AppAnalysisState?, Uint8List?)>(
      selector: (_, AnalysisProvider p) => (p.getState(id), p.iconFor(id)),
      builder: (BuildContext context, (AppAnalysisState?, Uint8List?) data, _) {
        final AppAnalysisState state = data.$1 ?? const AppAnalysisState();
        final bool exposed = state.status == AppStatus.exposed;
        final ColorScheme cs = context.colors;

        return Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Material(
            color: cs.surfaceContainer,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: groupRadius(index, count),
            ),
            child: InkWell(
              onTap: () => openAppDetail(context, package),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Row(
                  children: <Widget>[
                    AppIcon(label: package.label, bytes: data.$2, size: 44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            package.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          StatusPills(state: state),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (exposed)
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: cs.errorContainer,
                          shape: const CircleBorder(),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: cs.onErrorContainer,
                          ),
                        ),
                      )
                    else
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 22,
                        color: cs.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The verdict for one app as a row of small pills: which platforms it uses,
/// and the worst status across its services.
class StatusPills extends StatelessWidget {
  const StatusPills({super.key, required this.state});

  final AppAnalysisState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    final StatusColors sc = context.status;
    final AppStatus status = state.status;

    final List<Widget> pills = <Widget>[];

    // Platform pills, when a backend was found.
    for (final String platform in state.platforms) {
      final bool firebase = platform == 'Firebase';
      pills.add(
        Pill(
          platform,
          icon: firebase
              ? Icons.local_fire_department_rounded
              : Icons.bolt_rounded,
          background: firebase ? sc.firebase : cs.tertiaryContainer,
          foreground: firebase ? sc.onFirebase : cs.onTertiaryContainer,
        ),
      );
    }

    final int exposedCount = state.exposedFindings.length;
    final Widget statusPill = switch (status) {
      AppStatus.pending => Pill(
        'Waiting',
        icon: Icons.hourglass_empty_rounded,
        background: cs.surfaceContainerHighest,
        foreground: cs.onSurfaceVariant,
      ),
      AppStatus.analyzing => Pill(
        'Reading APK',
        busy: true,
        background: cs.surfaceContainerHighest,
        foreground: cs.onSurfaceVariant,
      ),
      AppStatus.checking => Pill(
        'Checking',
        busy: true,
        background: cs.surfaceContainerHighest,
        foreground: cs.onSurfaceVariant,
      ),
      AppStatus.exposed => Pill(
        exposedCount > 1 ? 'Exposed · $exposedCount' : 'Exposed',
        icon: Icons.lock_open_rounded,
        background: cs.error,
        foreground: cs.onError,
      ),
      AppStatus.secure => Pill(
        'Secure',
        icon: Icons.lock_rounded,
        background: sc.secure,
        foreground: sc.onSecure,
      ),
      AppStatus.incomplete => Pill(
        'Incomplete',
        icon: Icons.key_off_rounded,
        background: cs.surfaceContainerHighest,
        foreground: cs.onSurfaceVariant,
      ),
      AppStatus.unverified => Pill(
        "Couldn't check",
        icon: Icons.cloud_off_rounded,
        background: cs.surfaceContainerHighest,
        foreground: cs.onSurfaceVariant,
      ),
      AppStatus.noBackend => Pill(
        'No backend',
        icon: Icons.check_circle_outline_rounded,
        background: cs.surfaceContainerHighest,
        foreground: cs.onSurfaceVariant,
      ),
      AppStatus.error => Pill(
        "Couldn't read APK",
        icon: Icons.error_outline_rounded,
        background: cs.errorContainer,
        foreground: cs.onErrorContainer,
      ),
    };
    pills.add(statusPill);

    return Wrap(spacing: 6, runSpacing: 4, children: pills);
  }
}

/// Launcher icon, or a letter on an expressive shape until it has loaded.
class AppIcon extends StatelessWidget {
  const AppIcon({
    super.key,
    required this.label,
    required this.bytes,
    required this.size,
  });

  final String label;
  final Uint8List? bytes;
  final double size;

  static final List<RoundedPolygon> _shapes = <RoundedPolygon>[
    MaterialShapes.cookie9Sided,
    MaterialShapes.clover4Leaf,
    MaterialShapes.cookie6Sided,
    MaterialShapes.pentagon,
    MaterialShapes.gem,
    MaterialShapes.flower,
    MaterialShapes.cookie4Sided,
    MaterialShapes.sunny,
  ];

  @override
  Widget build(BuildContext context) {
    final Uint8List? data = bytes;
    final Widget child;
    if (data != null) {
      final int px = (size * MediaQuery.devicePixelRatioOf(context)).round();
      child = Image.memory(
        data,
        key: const ValueKey<String>('icon'),
        width: size,
        height: size,
        cacheWidth: px,
        cacheHeight: px,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _placeholder(context),
      );
    } else {
      child = _placeholder(context);
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: child,
    );
  }

  Widget _placeholder(BuildContext context) {
    final ColorScheme cs = context.colors;
    final String trimmed = label.trim();
    return ShapeBadge(
      key: const ValueKey<String>('placeholder'),
      shape: _shapes[label.hashCode.abs() % _shapes.length],
      color: cs.secondaryContainer,
      size: size,
      child: Text(
        trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w800,
          color: cs.onSecondaryContainer,
        ),
      ),
    );
  }
}
