import 'dart:typed_data';

import 'package:device_packages/device_packages.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:keyhole/src/pages/data_viewer_page.dart';
import 'package:keyhole/src/providers/analysis_provider.dart';
import 'package:keyhole/src/services/credentials.dart';
import 'package:keyhole/src/services/finding.dart';
import 'package:keyhole/src/theme/app_theme.dart';
import 'package:keyhole/src/widgets/app_tile.dart';
import 'package:keyhole/src/widgets/common.dart';
import 'package:url_launcher/url_launcher.dart';

/// Unit word for a service's exposed sample, e.g. "values", "files".
String unitFor(LeakService service) => switch (service) {
  LeakService.remoteConfig => 'values',
  LeakService.realtimeDatabase => 'keys',
  LeakService.firestore => 'collections',
  LeakService.cloudStorage => 'files',
  LeakService.supabase => 'fields',
};

class AppDetailPage extends StatelessWidget {
  const AppDetailPage({super.key, required this.package});

  final PackageInfo package;

  @override
  Widget build(BuildContext context) {
    final String id = package.key;
    return Scaffold(
      body: Selector<AnalysisProvider, (AppAnalysisState?, Uint8List?)>(
        selector: (_, AnalysisProvider p) => (p.getState(id), p.iconFor(id)),
        builder:
            (BuildContext context, (AppAnalysisState?, Uint8List?) data, _) {
              final AppAnalysisState state =
                  data.$1 ?? const AppAnalysisState();
              return CustomScrollView(
                slivers: <Widget>[
                  SliverAppBar(
                    pinned: true,
                    title: Text(
                      package.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    sliver: SliverList.list(
                      children: <Widget>[
                        _Header(package: package, icon: data.$2, state: state),
                        const SizedBox(height: 20),
                        ..._body(context, state),
                        const SizedBox(height: 20),
                        _Actions(package: package, state: state),
                      ],
                    ),
                  ),
                ],
              );
            },
      ),
    );
  }

  List<Widget> _body(BuildContext context, AppAnalysisState state) {
    final AppStatus status = state.status;
    if (status == AppStatus.analyzing || status == AppStatus.checking) {
      return <Widget>[
        const SizedBox(height: 40),
        const Center(child: ExpressiveLoader()),
        const SizedBox(height: 16),
        Center(
          child: Text(
            status == AppStatus.analyzing
                ? 'Reading the APK…'
                : 'Checking its backend…',
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ];
    }
    if (status == AppStatus.noBackend) {
      return <Widget>[_Note(_noteFor(status, state.credentials))];
    }
    if (status == AppStatus.error) {
      return <Widget>[_Note(state.credentials?.error ?? 'Scan failed')];
    }

    final List<Finding> findings = state.findings ?? const <Finding>[];
    if (findings.isEmpty) {
      return <Widget>[_Note(_noteFor(status, state.credentials))];
    }

    findings.sort(
      (Finding a, Finding b) => _rank(a.status).compareTo(_rank(b.status)),
    );
    return <Widget>[
      for (final Finding f in findings)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _FindingCard(package: package, finding: f),
        ),
      const SizedBox(height: 10),
      _Credentials(credentials: state.credentials),
    ];
  }

  static int _rank(FindingStatus s) => switch (s) {
    FindingStatus.exposed => 0,
    FindingStatus.unverified => 1,
    FindingStatus.incomplete => 2,
    FindingStatus.secure => 3,
  };

  static String _noteFor(AppStatus status, AppCredentials? creds) =>
      switch (status) {
        AppStatus.noBackend =>
          'No Firebase or Supabase credentials were found in this APK.',
        AppStatus.incomplete =>
          'A backend was detected, but the APK was missing something needed '
              'to check it (an API key, URL or bucket).',
        AppStatus.unverified =>
          "Couldn't reach the backend to check it. Pull to refresh or scan "
              'again when you are online.',
        _ => 'Nothing exposed was found.',
      };
}

class _Header extends StatelessWidget {
  const _Header({
    required this.package,
    required this.icon,
    required this.state,
  });

  final PackageInfo package;
  final Uint8List? icon;
  final AppAnalysisState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AppIcon(label: package.label, bytes: icon, size: 64),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                package.label,
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 2),
              Text(
                <String>[
                  package.key,
                  if (package.versionName != null) 'v${package.versionName}',
                ].join('  ·  '),
                style: context.text.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              StatusPills(state: state),
            ],
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        text,
        style: context.text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),
    );
  }
}

class _FindingCard extends StatelessWidget {
  const _FindingCard({required this.package, required this.finding});

  final PackageInfo package;
  final Finding finding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = context.colors;
    final StatusColors sc = context.status;
    final bool exposed = finding.isExposed;

    final (
      Color bg,
      Color fg,
      String label,
      IconData icon,
    ) = switch (finding.status) {
      FindingStatus.exposed => (
        cs.error,
        cs.onError,
        finding.itemCount != null
            ? 'Exposed · ${finding.itemCount} ${unitFor(finding.service)}'
            : 'Exposed',
        Icons.lock_open_rounded,
      ),
      FindingStatus.secure => (
        sc.secure,
        sc.onSecure,
        'Secure',
        Icons.lock_rounded,
      ),
      FindingStatus.unverified => (
        cs.surfaceContainerHighest,
        cs.onSurfaceVariant,
        "Couldn't check",
        Icons.cloud_off_rounded,
      ),
      FindingStatus.incomplete => (
        cs.surfaceContainerHighest,
        cs.onSurfaceVariant,
        'Incomplete',
        Icons.key_off_rounded,
      ),
    };

    final Map<String, dynamic>? sample = finding.sample;

    return Container(
      decoration: BoxDecoration(
        color: exposed ? cs.errorContainer : cs.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      finding.service.label,
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: exposed ? cs.onErrorContainer : cs.onSurface,
                      ),
                    ),
                    Text(
                      finding.service.platform,
                      style: context.text.bodySmall?.copyWith(
                        color: exposed
                            ? cs.onErrorContainer.withValues(alpha: 0.8)
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Pill(label, icon: icon, background: bg, foreground: fg),
            ],
          ),
          if (finding.target != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              finding.target!,
              style: mono.copyWith(
                fontSize: 12,
                color: exposed
                    ? cs.onErrorContainer.withValues(alpha: 0.9)
                    : cs.onSurfaceVariant,
              ),
            ),
          ],
          if (finding.message != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              finding.message!,
              style: context.text.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              if (exposed && sample != null && sample.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DataViewerPage(
                        title: package.label,
                        subtitle: finding.service.label,
                        data: sample,
                        unit: unitFor(finding.service),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_rounded, size: 18),
                  label: const Text('View data'),
                ),
              if (exposed && sample != null && sample.isNotEmpty)
                const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(finding.service.fixUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('How to fix'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Collapsible dump of everything pulled from the APK, for the report.
class _Credentials extends StatelessWidget {
  const _Credentials({required this.credentials});

  final AppCredentials? credentials;

  @override
  Widget build(BuildContext context) {
    final AppCredentials? c = credentials;
    if (c == null || !c.hasBackend) return const SizedBox.shrink();

    final List<(String, List<String>)> groups = <(String, List<String>)>[
      ('Google App IDs', c.googleAppIds),
      ('Google API keys', c.googleApiKeys),
      ('Realtime Database', c.realtimeDbUrls),
      ('Storage buckets', c.storageBuckets),
      ('Supabase URLs', c.supabaseUrls),
      ('Supabase keys', c.supabaseKeys),
    ];

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(24),
        ),
        child: ExpansionTile(
          title: Text(
            'Extracted credentials',
            style: context.text.titleSmall,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            for (final (String title, List<String> values) in groups)
              if (values.isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      style: context.text.labelMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                for (final String v in values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: CopyBlock(v, what: title),
                  ),
              ],
          ],
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.package, required this.state});

  final PackageInfo package;
  final AppAnalysisState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: state.isBusy
                ? null
                : () => context.read<AnalysisProvider>().reanalyzePackage(
                    package,
                  ),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(state.isBusy ? 'Scanning…' : 'Scan again'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: package.id == null
                ? null
                : () => DevicePackages.openPackageSettings(package.id!),
            icon: const Icon(Icons.info_outline_rounded),
            label: const Text('App info'),
          ),
        ),
      ],
    );
  }
}
