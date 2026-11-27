import 'package:device_packages/device_packages.dart';
import 'package:expressive_refresh_indicator/expressive_refresh_indicator.dart';
import 'package:flutter/material.dart';
import 'package:material_shapes/material_shapes.dart';
import 'package:material_wavy_progress_indicator/material_wavy_progress_indicator.dart';
import 'package:provider/provider.dart';
import 'package:keyhole/src/pages/settings_page.dart';
import 'package:keyhole/src/providers/analysis_provider.dart';
import 'package:keyhole/src/theme/app_theme.dart';
import 'package:keyhole/src/widgets/app_tile.dart';
import 'package:keyhole/src/widgets/common.dart';
import 'package:keyhole/src/widgets/toggles.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final AnalysisProvider provider = context.read<AnalysisProvider>();
    final ({bool loading, String? error}) load = context.select(
      (AnalysisProvider p) =>
          (loading: p.isLoadingPackages, error: p.loadError),
    );
    final bool ready = !load.loading && load.error == null;

    final Widget scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverAppBar.large(
          title: const Text('Keyhole'),
          actions: <Widget>[
            if (ready) const _RescanButton(),
            IconButton(
              icon: const Icon(Icons.settings_rounded),
              tooltip: 'Settings',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        if (load.loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _Message(
              leading: ExpressiveLoader(size: 72),
              title: 'Finding installed apps',
            ),
          )
        else if (load.error != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _Message(
              leading: ShapeBadge(
                shape: MaterialShapes.cookie9Sided,
                color: context.colors.errorContainer,
                size: 96,
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 40,
                  color: context.colors.onErrorContainer,
                ),
              ),
              title: "Couldn't list installed apps",
              body: load.error,
              action: FilledButton.icon(
                onPressed: provider.loadPackages,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ),
          )
        else ...<Widget>[
          const SliverToBoxAdapter(child: _ScanProgress()),
          const SliverPersistentHeader(pinned: true, delegate: _FilterHeader()),
          const _AppList(),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 24,
            ),
          ),
        ],
      ],
    );

    return Scaffold(
      body: ready
          ? ExpressiveRefreshIndicator(
              onRefresh: provider.refresh,
              // The scheme's container tones sit too close together here,
              // so use a pair that always contrasts.
              color: context.colors.onPrimary,
              backgroundColor: context.colors.primary,
              edgeOffset: MediaQuery.paddingOf(context).top + kToolbarHeight,
              child: scroll,
            )
          : scroll,
    );
  }
}

class _RescanButton extends StatelessWidget {
  const _RescanButton();

  @override
  Widget build(BuildContext context) {
    final bool scanning = context.select(
      (AnalysisProvider p) => p.isAnalyzing,
    );
    return IconButton(
      icon: const Icon(Icons.refresh_rounded),
      tooltip: 'Scan all apps again',
      onPressed: scanning ? null : () => _confirm(context),
    );
  }

  Future<void> _confirm(BuildContext context) async {
    final AnalysisProvider provider = context.read<AnalysisProvider>();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Scan everything again?'),
        content: const Text(
          'Saved results are thrown away and every installed app is scanned '
          'from scratch.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Scan again'),
          ),
        ],
      ),
    );
    if (ok ?? false) provider.reanalyzeAll();
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.leading,
    required this.title,
    this.body,
    this.action,
  });

  final Widget leading;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 64),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            leading,
            const SizedBox(height: 24),
            Text(
              title,
              style: context.text.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (body != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                body!,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: 24),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// A slim progress line, shown only while a scan is running.
class _ScanProgress extends StatelessWidget {
  const _ScanProgress();

  @override
  Widget build(BuildContext context) {
    final ScanSummary s = context.select((AnalysisProvider p) => p.summary);
    final ColorScheme cs = context.colors;
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !s.isScanning
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: WavyLinearProgressIndicator(
                      value: s.runProgress,
                      color: cs.primary,
                      trackColor: cs.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    '${s.runDone} / ${s.runTotal}',
                    style: context.text.labelLarge?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Search box and filter chips; stays put while the list scrolls under it.
class _FilterHeader extends SliverPersistentHeaderDelegate {
  const _FilterHeader();

  static const double _height = 8 + 52 + 10 + 44 + 10;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  bool shouldRebuild(_FilterHeader oldDelegate) => false;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return ColoredBox(
      color: context.colors.surface,
      child: const Column(
        children: <Widget>[
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(height: 52, child: _SearchField()),
          ),
          SizedBox(height: 10),
          _FilterChips(),
          SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField();

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: context.read<AnalysisProvider>().query,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    final AnalysisProvider provider = context.read<AnalysisProvider>();
    return TextField(
      controller: _controller,
      onChanged: provider.setQuery,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      textInputAction: TextInputAction.search,
      autocorrect: false,
      decoration: InputDecoration(
        hintText: 'Search apps or package names',
        filled: true,
        fillColor: cs.surfaceContainerHigh,
        contentPadding: EdgeInsets.zero,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: ListenableBuilder(
          listenable: _controller,
          builder: (BuildContext context, _) => _controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Clear search',
                  onPressed: () {
                    _controller.clear();
                    provider.setQuery('');
                  },
                ),
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(26)),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips();

  @override
  Widget build(BuildContext context) {
    final AppFilter filter = context.select(
      (AnalysisProvider p) => p.currentFilter,
    );
    final Map<AppFilter, int> counts = context.select(
      (AnalysisProvider p) => p.filterCounts,
    );
    return SpringChips<AppFilter>(
      values: AppFilter.values,
      labels: <String>[for (final AppFilter f in AppFilter.values) f.label],
      counts: <int>[for (final AppFilter f in AppFilter.values) counts[f] ?? 0],
      selected: filter,
      onChanged: context.read<AnalysisProvider>().setFilter,
    );
  }
}

class _AppList extends StatelessWidget {
  const _AppList();

  @override
  Widget build(BuildContext context) {
    final List<PackageInfo> apps = context.select(
      (AnalysisProvider p) => p.visiblePackages,
    );

    if (apps.isEmpty) {
      final AnalysisProvider p = context.read<AnalysisProvider>();
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _Message(
          leading: ShapeBadge(
            shape: MaterialShapes.clover4Leaf,
            color: context.colors.secondaryContainer,
            size: 88,
            child: Icon(
              Icons.search_off_rounded,
              size: 36,
              color: context.colors.onSecondaryContainer,
            ),
          ),
          title: p.packages.isEmpty ? 'No apps found' : 'Nothing matches',
          body: p.packages.isEmpty
              ? 'No user-installed apps on this device.'
              : 'Try another filter or search.',
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: apps.length,
        itemBuilder: (BuildContext context, int i) => AppTile(
          key: ValueKey<String>(apps[i].key),
          package: apps[i],
          index: i,
          count: apps.length,
        ),
      ),
    );
  }
}
