import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_shapes/material_shapes.dart';
import 'package:keyhole/src/theme/app_theme.dart';
import 'package:keyhole/src/widgets/common.dart';
import 'package:keyhole/src/widgets/toggles.dart';

enum ConfigViewMode { list, table, json }

enum ConfigValueType {
  string('Text', Icons.text_fields_rounded),
  number('Number', Icons.numbers_rounded),
  boolean('Boolean', Icons.toggle_on_rounded),
  object('Object', Icons.data_object_rounded),
  array('List', Icons.data_array_rounded),
  other('Value', Icons.code_rounded);

  const ConfigValueType(this.label, this.icon);
  final String label;
  final IconData icon;

  static ConfigValueType of(Object? value) {
    if (value is Map) return object;
    if (value is List) return array;
    if (value is bool) return boolean;
    if (value is num) return number;
    if (value is String) {
      final String lower = value.toLowerCase();
      if (lower == 'true' || lower == 'false') return boolean;
      if (num.tryParse(value) != null) return number;
      return string;
    }
    return other;
  }

  (Color, Color) colors(BuildContext context) {
    final ColorScheme cs = context.colors;
    final StatusColors sc = context.status;
    return switch (this) {
      string => (cs.primaryContainer, cs.onPrimaryContainer),
      number => (sc.secure, sc.onSecure),
      boolean => (sc.firebase, sc.onFirebase),
      object => (cs.tertiaryContainer, cs.onTertiaryContainer),
      array => (cs.secondaryContainer, cs.onSecondaryContainer),
      other => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
  }
}

/// One key with everything the views need, worked out once up front rather
/// than re-encoded on every rebuild.
class ConfigEntry {
  ConfigEntry(this.key, Object? value)
    : type = ConfigValueType.of(value),
      text = value is Map || value is List
          ? const JsonEncoder.withIndent('  ').convert(value)
          : '$value' {
    final String firstLine = text.split('\n').first;
    oneLine = text.length > 80 || text.contains('\n')
        ? '${firstLine.substring(0, math.min(80, firstLine.length))}…'
        : text;
    isLong = text.length > 160 || '\n'.allMatches(text).length >= 4;
  }

  final String key;
  final ConfigValueType type;
  final String text;
  late final String oneLine;
  late final bool isLong;
}

/// Shows a map of exposed data (Remote Config values, DB keys, collection or
/// file names, a Supabase row) in list, table and raw-JSON views.
class DataViewerPage extends StatefulWidget {
  const DataViewerPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.data,
    this.unit = 'items',
  });

  final String title;
  final String subtitle;
  final Map<String, dynamic> data;

  /// What the top-level keys represent, e.g. "values", "keys", "files".
  final String unit;

  @override
  State<DataViewerPage> createState() => _DataViewerPageState();
}

class _DataViewerPageState extends State<DataViewerPage> {
  ConfigViewMode _mode = ConfigViewMode.list;

  late final List<ConfigEntry> _entries = <ConfigEntry>[
    for (final String key in widget.data.keys.toList()..sort())
      ConfigEntry(key, widget.data[key]),
  ];
  late final String _json = const JsonEncoder.withIndent(
    '  ',
  ).convert(widget.data);

  final Set<String> _expanded = <String>{};

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    final int n = _entries.length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleLarge,
            ),
            Text(
              '${widget.subtitle}  ·  $n ${widget.unit}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (n > 0)
            IconButton(
              icon: const Icon(Icons.copy_all_rounded),
              tooltip: 'Copy all as JSON',
              onPressed: () => copyText(context, _json, 'Copied all as JSON'),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: n == 0
          ? const _EmptyState()
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ConnectedButtonGroup<ConfigViewMode>(
                    values: ConfigViewMode.values,
                    labels: const <String>['List', 'Table', 'JSON'],
                    icons: const <IconData>[
                      Icons.view_agenda_rounded,
                      Icons.table_rows_rounded,
                      Icons.data_object_rounded,
                    ],
                    selected: _mode,
                    onChanged: (ConfigViewMode m) => setState(() => _mode = m),
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    child: KeyedSubtree(
                      key: ValueKey<ConfigViewMode>(_mode),
                      child: switch (_mode) {
                        ConfigViewMode.list => _ListView(
                          entries: _entries,
                          expanded: _expanded,
                          onToggle: (String key) => setState(() {
                            if (!_expanded.remove(key)) _expanded.add(key);
                          }),
                        ),
                        ConfigViewMode.table => _TableView(entries: _entries),
                        ConfigViewMode.json => _JsonView(json: _json),
                      },
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ShapeBadge(
              shape: MaterialShapes.softBurst,
              color: cs.errorContainer,
              size: 96,
              child: Icon(
                Icons.lock_open_rounded,
                size: 40,
                color: cs.onErrorContainer,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Open, but empty',
              style: context.text.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'The service answered the request, but returned no data.',
              style: context.text.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

double _bottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 24;

void _showValueSheet(BuildContext context, ConfigEntry entry) {
  final (Color bg, Color fg) = entry.type.colors(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheet) => DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 1,
      expand: false,
      builder: (BuildContext sheet, ScrollController controller) => Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
            child: Row(
              children: <Widget>[
                ShapeBadge(
                  shape: MaterialShapes.cookie6Sided,
                  color: bg,
                  size: 44,
                  child: Icon(entry.type.icon, size: 22, color: fg),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    entry.key,
                    style: sheet.text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.copy_rounded),
                  tooltip: 'Copy value',
                  onPressed: () {
                    Navigator.pop(sheet);
                    copyText(context, entry.text, 'Copied "${entry.key}"');
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: controller,
              padding: EdgeInsets.fromLTRB(20, 0, 20, _bottomInset(sheet)),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: sheet.colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: SelectableText(
                      entry.text,
                      style: mono.copyWith(
                        fontSize: 13,
                        color: sheet.colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ListView extends StatelessWidget {
  const _ListView({
    required this.entries,
    required this.expanded,
    required this.onToggle,
  });

  final List<ConfigEntry> entries;
  final Set<String> expanded;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 0, 16, _bottomInset(context)),
      itemCount: entries.length,
      itemBuilder: (BuildContext context, int i) => _ConfigCard(
        key: ValueKey<String>(entries[i].key),
        entry: entries[i],
        radius: groupRadius(i, entries.length),
        expanded: expanded.contains(entries[i].key),
        onToggle: () => onToggle(entries[i].key),
      ),
    );
  }
}

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({
    super.key,
    required this.entry,
    required this.radius,
    required this.expanded,
    required this.onToggle,
  });

  final ConfigEntry entry;
  final BorderRadius radius;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    final (Color bg, Color fg) = entry.type.colors(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: cs.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          onTap: () => copyText(context, entry.text, 'Copied "${entry.key}"'),
          onLongPress: () => _showValueSheet(context, entry),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ShapeBadge(
                      shape: MaterialShapes.cookie6Sided,
                      color: bg,
                      size: 36,
                      child: Icon(entry.type.icon, size: 18, color: fg),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.key,
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(entry.type.label, background: bg, foreground: fg),
                  ],
                ),
                const SizedBox(height: 12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topLeft,
                        child: Text(
                          entry.text.isEmpty ? '(empty)' : entry.text,
                          maxLines: entry.isLong && !expanded ? 4 : null,
                          overflow: entry.isLong && !expanded
                              ? TextOverflow.fade
                              : null,
                          style: mono.copyWith(
                            fontSize: 13,
                            color: entry.text.isEmpty
                                ? cs.onSurfaceVariant
                                : cs.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (entry.isLong)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: TextButton.icon(
                        onPressed: onToggle,
                        icon: Icon(
                          expanded
                              ? Icons.unfold_less_rounded
                              : Icons.unfold_more_rounded,
                          size: 18,
                        ),
                        label: Text(expanded ? 'Show less' : 'Show all'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TableView extends StatelessWidget {
  const _TableView({required this.entries});

  final List<ConfigEntry> entries;

  static const double _keyWidth = 220;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    final double width = math.max(MediaQuery.sizeOf(context).width, 640);
    final TextStyle? head = context.text.labelLarge?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: FontWeight.w800,
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: width,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 4, 32, 10),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: _keyWidth,
                    child: Text('Key', style: head),
                  ),
                  Expanded(child: Text('Value', style: head)),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.fromLTRB(16, 0, 16, _bottomInset(context)),
                itemCount: entries.length,
                itemBuilder: (BuildContext context, int i) {
                  final ConfigEntry e = entries[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Material(
                      color: cs.surfaceContainer,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: groupRadius(i, entries.length, outer: 20),
                      ),
                      child: InkWell(
                        onTap: () => _showValueSheet(context, e),
                        onLongPress: () =>
                            copyText(context, e.key, 'Key copied'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: _keyWidth,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 16),
                                  child: Text(
                                    e.key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodyMedium?.copyWith(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  e.oneLine,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: mono.copyWith(
                                    fontSize: 12.5,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JsonView extends StatelessWidget {
  const _JsonView({required this.json});

  final String json;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return Stack(
      children: <Widget>[
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, _bottomInset(context) + 72),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: cs.surfaceContainer,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(
                  json,
                  style: mono.copyWith(fontSize: 13, color: cs.onSurface),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 20,
          bottom: _bottomInset(context),
          child: FloatingActionButton.extended(
            onPressed: () => copyText(context, json, 'JSON copied'),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy'),
          ),
        ),
      ],
    );
  }
}
