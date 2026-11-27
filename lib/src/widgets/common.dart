import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_shapes/material_shapes.dart';
import 'package:motor/motor.dart';
import 'package:keyhole/src/theme/app_theme.dart';

/// Springy press feedback: the child dips while held and overshoots back,
/// the signature Material 3 Expressive "squish".
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.95,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: SingleMotionBuilder(
        motion: const MaterialSpringMotion.expressiveSpatialFast(),
        value: _down ? widget.pressedScale : 1.0,
        child: widget.child,
        builder: (BuildContext context, double s, Widget? child) =>
            Transform.scale(scale: s, child: child),
      ),
    );
  }
}

/// A child sitting inside one of the Material 3 Expressive shapes.
class ShapeBadge extends StatelessWidget {
  const ShapeBadge({
    super.key,
    required this.shape,
    required this.color,
    required this.size,
    this.child,
  });

  final RoundedPolygon shape;
  final Color color;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color,
          shape: MaterialShapeBorder(shape: shape),
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// A big expressive shape that slowly spins — decorative backdrop for heroes.
class SpinningShape extends StatefulWidget {
  const SpinningShape({
    super.key,
    required this.shape,
    required this.color,
    required this.size,
    this.period = const Duration(seconds: 40),
  });

  final RoundedPolygon shape;
  final Color color;
  final double size;
  final Duration period;

  @override
  State<SpinningShape> createState() => _SpinningShapeState();
}

class _SpinningShapeState extends State<SpinningShape>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void didUpdateWidget(SpinningShape old) {
    super.didUpdateWidget(old);
    if (old.period != widget.period) {
      _c.duration = widget.period;
      if (_c.isAnimating) _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: RotationTransition(
        turns: _c,
        child: ShapeBadge(
          shape: widget.shape,
          color: widget.color,
          size: widget.size,
        ),
      ),
    );
  }
}

/// Small pill label, e.g. "EXPOSED", "FIREBASE".
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    required this.background,
    required this.foreground,
    this.icon,
    this.busy = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  /// Shows a small spinner in place of the icon.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (busy) ...<Widget>[
              SizedBox.square(
                dimension: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 6),
            ] else if (icon != null) ...<Widget>[
              Icon(icon, size: 13, color: foreground),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: context.text.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The morphing Material 3 Expressive loading indicator.
class ExpressiveLoader extends StatelessWidget {
  const ExpressiveLoader({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: LoadingIndicator.contained(
      containerColor: context.colors.primary,
      activeIndicatorColor: context.colors.onPrimary,
    ),
  );
}

/// Corner radii for item [index] of a grouped list: big on the group's outer
/// corners, small where items meet.
BorderRadius groupRadius(int index, int count, {double outer = 28}) =>
    BorderRadius.vertical(
      top: Radius.circular(index == 0 ? outer : 8),
      bottom: Radius.circular(index == count - 1 ? outer : 8),
    );

/// Grouped list: the group's outer corners are big, inner ones small.
class Group extends StatelessWidget {
  const Group({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      for (int i = 0; i < children.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Material(
            color: context.colors.surfaceContainer,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: groupRadius(i, children.length),
            ),
            child: children[i],
          ),
        ),
    ],
  );
}

/// Section label above a [Group].
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 20, 8, 10),
    child: Text(
      text,
      style: context.text.labelLarge?.copyWith(
        color: context.colors.primary,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
}

Future<void> copyText(BuildContext context, String text, String toast) async {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(toast), duration: const Duration(seconds: 2)),
    );
}

/// A block of fixed-width text that copies itself when tapped.
class CopyBlock extends StatelessWidget {
  const CopyBlock(this.value, {super.key, required this.what});

  final String value;

  /// Name used in the "copied" toast, e.g. "API key".
  final String what;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return Material(
      color: cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => copyText(context, value, '$what copied'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  value,
                  style: mono.copyWith(fontSize: 13, color: cs.onSurface),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.copy_rounded, size: 18, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
