import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:motor/motor.dart';
import 'package:keyhole/src/theme/app_theme.dart';

/// Material 3 Expressive *connected button group*: segments share inner
/// corners, and the selected one rounds out to a pill.
class ConnectedButtonGroup<T> extends StatelessWidget {
  const ConnectedButtonGroup({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.icons,
    this.height = 48,
  });

  final List<T> values;
  final List<String> labels;
  final List<IconData>? icons;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return SizedBox(
      height: height,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < values.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: SingleMotionBuilder(
                motion: const MaterialSpringMotion.expressiveSpatialFast(),
                value: values[i] == selected ? 1.0 : 0.0,
                builder: (BuildContext context, double t, _) {
                  final double tc = t.clamp(0.0, 1.0);
                  const double inner = 8;
                  final double outer = height / 2;
                  final double selInner = (inner + (outer - inner) * t).clamp(
                    0.0,
                    outer,
                  );
                  final Radius l = Radius.circular(i == 0 ? outer : selInner);
                  final Radius r = Radius.circular(
                    i == values.length - 1 ? outer : selInner,
                  );
                  final Color fg = Color.lerp(
                    cs.onSurfaceVariant,
                    cs.onPrimary,
                    tc,
                  )!;
                  return Material(
                    color: Color.lerp(
                      cs.surfaceContainerHighest,
                      cs.primary,
                      tc,
                    ),
                    animationDuration: Duration.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.horizontal(left: l, right: r),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onChanged(values[i]);
                      },
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (icons != null) ...<Widget>[
                              Icon(icons![i], size: 18, color: fg),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              labels[i],
                              style: context.text.labelLarge?.copyWith(
                                color: fg,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Horizontal strip of spring-morphing filter chips: squarish when idle, a
/// filled pill when selected. Each chip can carry a count.
class SpringChips<T> extends StatelessWidget {
  const SpringChips({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.counts,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final List<T> values;
  final List<String> labels;
  final List<int>? counts;
  final T selected;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          return _RevealWhenSelected(
            selected: values[i] == selected,
            child: SingleMotionBuilder(
              motion: const MaterialSpringMotion.standardSpatialFast(),
              value: values[i] == selected ? 1.0 : 0.0,
              builder: (BuildContext context, double t, _) {
                final double tc = t.clamp(0.0, 1.0);
                final Color fg = Color.lerp(
                  cs.onSurfaceVariant,
                  cs.onPrimary,
                  tc,
                )!;
                return Material(
                  color: Color.lerp(cs.surfaceContainerHigh, cs.primary, tc),
                  animationDuration: Duration.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      (12 + 10 * t).clamp(0.0, 30.0),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(values[i]);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            labels[i],
                            style: context.text.labelLarge?.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (counts != null) ...<Widget>[
                            const SizedBox(width: 8),
                            Text(
                              '${counts![i]}',
                              style: context.text.labelLarge?.copyWith(
                                color: fg.withValues(alpha: 0.7),
                                fontWeight: FontWeight.w800,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Scrolls its chip into the middle of the strip when it becomes selected.
class _RevealWhenSelected extends StatefulWidget {
  const _RevealWhenSelected({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  State<_RevealWhenSelected> createState() => _RevealWhenSelectedState();
}

class _RevealWhenSelectedState extends State<_RevealWhenSelected> {
  @override
  void didUpdateWidget(_RevealWhenSelected old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final RenderObject? box = context.findRenderObject();
        if (box == null) return;
        // Only the chip strip itself — not the page it sits in.
        Scrollable.maybeOf(context)?.position.ensureVisible(
          box,
          alignment: 0.5,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
