import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:device_packages/device_packages.dart';
import 'package:flutter/foundation.dart';
import 'package:keyhole/src/services/apk_analyzer.dart';
import 'package:keyhole/src/services/credentials.dart';
import 'package:keyhole/src/services/finding.dart';
import 'package:keyhole/src/services/probes.dart';
import 'package:keyhole/src/services/storage_service.dart';

/// Where one app is in the scan, in the order the UI cares about.
enum AppStatus {
  pending,
  analyzing,
  checking,

  /// At least one service is publicly readable.
  exposed,

  /// Backend found; every service that could be checked refused access.
  secure,

  /// Credentials found, but something needed to run a check was missing.
  incomplete,

  /// Backend found, but no check could reach a verdict (offline, timeout).
  unverified,

  /// No backend credentials in the APK.
  noBackend,

  /// The APK could not be read.
  error,
}

@immutable
class AppAnalysisState {
  const AppAnalysisState({
    this.credentials,
    this.findings,
    this.isAnalyzingApk = false,
    this.isChecking = false,
  });

  final AppCredentials? credentials;

  /// Null until the app has been probed.
  final List<Finding>? findings;
  final bool isAnalyzingApk;
  final bool isChecking;

  bool get isBusy => isAnalyzingApk || isChecking;

  List<String> get platforms => credentials?.platforms ?? const <String>[];

  List<Finding> get exposedFindings => <Finding>[
    for (final Finding f in findings ?? const <Finding>[])
      if (f.isExposed) f,
  ];

  AppStatus get status {
    if (isAnalyzingApk) return AppStatus.analyzing;
    if (isChecking) return AppStatus.checking;
    final AppCredentials? creds = credentials;
    if (creds == null) return AppStatus.pending;
    if (creds.error != null) return AppStatus.error;
    if (!creds.hasBackend) return AppStatus.noBackend;

    final List<Finding>? found = findings;
    if (found == null) {
      return creds.probableServices.isEmpty
          ? AppStatus.incomplete
          : AppStatus.pending;
    }
    if (found.any((Finding f) => f.isExposed)) return AppStatus.exposed;
    // An unknown verdict outranks a secure one: we can't call the app secure
    // while a service couldn't be reached, and it gets retried next launch.
    if (found.any((Finding f) => f.status == FindingStatus.unverified)) {
      return AppStatus.unverified;
    }
    if (found.any((Finding f) => f.status == FindingStatus.secure)) {
      return AppStatus.secure;
    }
    // Nothing conclusive came back.
    return creds.probableServices.isEmpty
        ? AppStatus.incomplete
        : AppStatus.unverified;
  }
}

enum AppFilter {
  all('All'),
  exposed('Exposed'),
  secure('Secure'),
  firebase('Firebase'),
  supabase('Supabase'),
  clean('Clean');

  const AppFilter(this.label);
  final String label;

  bool matches(AppStatus status, List<String> platforms) => switch (this) {
    AppFilter.all => true,
    AppFilter.exposed => status == AppStatus.exposed,
    AppFilter.secure => status == AppStatus.secure,
    AppFilter.firebase => platforms.contains('Firebase'),
    AppFilter.supabase => platforms.contains('Supabase'),
    AppFilter.clean => status == AppStatus.noBackend,
  };
}

/// Numbers for the scan-progress line. Value-equal so `Selector` can skip
/// rebuilds.
@immutable
class ScanSummary {
  const ScanSummary({
    this.total = 0,
    this.exposed = 0,
    this.unverified = 0,
    this.isScanning = false,
    this.runTotal = 0,
    this.runDone = 0,
  });

  final int total;
  final int exposed;
  final int unverified;
  final bool isScanning;
  final int runTotal;
  final int runDone;

  double get runProgress => runTotal > 0 ? runDone / runTotal : 0;

  @override
  bool operator ==(Object other) =>
      other is ScanSummary &&
      other.total == total &&
      other.exposed == exposed &&
      other.unverified == unverified &&
      other.isScanning == isScanning &&
      other.runTotal == runTotal &&
      other.runDone == runDone;

  @override
  int get hashCode =>
      Object.hash(total, exposed, unverified, isScanning, runTotal, runDone);
}

extension PackageInfoX on PackageInfo {
  String get key => id ?? name ?? '';
  String get label => name ?? id ?? 'Unknown app';
  String get signature => '${versionName ?? ''}|${length ?? 0}';
}

class _Job {
  const _Job(this.package, {this.probeOnly = false});
  final PackageInfo package;

  /// Credentials are already known; only the network probes are owed.
  final bool probeOnly;
}

/// Lets at most [limit] futures run at once.
class _Gate {
  _Gate(this.limit);
  final int limit;
  int _running = 0;
  final Queue<Completer<void>> _waiting = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() task) async {
    if (_running >= limit) {
      final Completer<void> turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      return await task();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else {
        _running--;
      }
    }
  }
}

class AnalysisProvider extends ChangeNotifier {
  /// APK parsing is CPU-bound: one isolate per spare core, within reason.
  static final int _apkWorkers = math.min(
    6,
    math.max(2, Platform.numberOfProcessors - 1),
  );

  /// Network probes only wait on I/O, so they get their own, wider lane.
  final _Gate _netGate = _Gate(8);

  List<PackageInfo> _packages = const <PackageInfo>[];
  final Map<String, AppAnalysisState> _states = <String, AppAnalysisState>{};
  final Map<String, Uint8List> _icons = <String, Uint8List>{};
  final Set<String> _inFlight = <String>{};

  bool _isLoadingPackages = true;
  String? _loadError;
  AppFilter _filter = AppFilter.all;
  String _query = '';

  int _activeRuns = 0;
  int _runTotal = 0;
  int _runDone = 0;

  bool _dirty = true;
  List<PackageInfo> _visible = const <PackageInfo>[];
  Map<AppFilter, int> _counts = const <AppFilter, int>{};
  ScanSummary _summary = const ScanSummary();

  Timer? _notifyTimer;
  bool _disposed = false;

  bool get isLoadingPackages => _isLoadingPackages;
  String? get loadError => _loadError;
  bool get isAnalyzing => _activeRuns > 0;
  AppFilter get currentFilter => _filter;
  String get query => _query;
  List<PackageInfo> get packages => _packages;

  List<PackageInfo> get visiblePackages {
    _refreshDerived();
    return _visible;
  }

  Map<AppFilter, int> get filterCounts {
    _refreshDerived();
    return _counts;
  }

  ScanSummary get summary {
    _refreshDerived();
    return _summary;
  }

  AppAnalysisState? getState(String packageId) => _states[packageId];
  Uint8List? iconFor(String packageId) => _icons[packageId];

  void setFilter(AppFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    _changed(immediate: true);
  }

  void setQuery(String value) {
    final String next = value.trim().toLowerCase();
    if (_query == next) return;
    _query = next;
    _changed(immediate: true);
  }

  // ---------------------------------------------------------------- loading

  Future<void> loadPackages({bool showLoading = true}) async {
    if (showLoading) {
      _isLoadingPackages = true;
      _loadError = null;
      _changed(immediate: true);
    }

    final List<_Job> jobs = <_Job>[];
    try {
      await StorageService.init();

      final List<PackageInfo> packages =
          await DevicePackages.getInstalledPackages(
            includeIcon: false,
            includeSystemPackages: false,
          );
      packages.sort(
        (PackageInfo a, PackageInfo b) =>
            a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );

      final Set<String> installed = <String>{
        for (final PackageInfo p in packages) p.key,
      };
      StorageService.retainOnly(installed);
      _states.removeWhere((String id, _) => !installed.contains(id));
      _icons.removeWhere((String id, _) => !installed.contains(id));

      for (final PackageInfo package in packages) {
        final String id = package.key;
        if (_inFlight.contains(id)) continue;

        CachedAppData? cached = StorageService.getAppData(id);
        if (cached != null && cached.signature == null) {
          cached = cached.withSignature(package.signature);
          StorageService.saveAppData(cached);
        }
        if (cached == null || cached.signature != package.signature) {
          _states.remove(id);
          jobs.add(_Job(package));
          continue;
        }

        final AppAnalysisState state = AppAnalysisState(
          credentials: cached.credentials,
          findings: cached.findings,
        );
        _states[id] = state;
        if (state.status == AppStatus.unverified) {
          jobs.add(_Job(package, probeOnly: true));
        }
      }

      _packages = packages;
      _loadError = null;
    } catch (e) {
      _loadError = '$e';
    }

    _isLoadingPackages = false;
    _changed(immediate: true);

    if (_loadError != null) return;
    unawaited(_loadIcons());
    await _scan(jobs);
  }

  Future<void> refresh() => loadPackages(showLoading: false);

  Future<void> _loadIcons() async {
    try {
      final List<PackageInfo> withIcons =
          await DevicePackages.getInstalledPackages(
            includeIcon: true,
            includeSystemPackages: false,
          );
      for (final PackageInfo p in withIcons) {
        final Uint8List? icon = p.icon;
        if (icon != null && icon.isNotEmpty) _icons[p.key] = icon;
      }
      _changed();
    } catch (_) {}
  }

  // --------------------------------------------------------------- scanning

  Future<void> reanalyzeAll() async {
    if (isAnalyzing) return;
    await StorageService.clearCache();
    _states.clear();
    await _scan(<_Job>[for (final PackageInfo p in _packages) _Job(p)]);
  }

  Future<void> scanPending() async {
    if (isAnalyzing) return;
    await _scan(<_Job>[
      for (final PackageInfo p in _packages)
        if (_states[p.key] == null) _Job(p),
    ]);
  }

  Future<void> reanalyzePackage(PackageInfo package) async {
    if (_inFlight.contains(package.key)) return;
    StorageService.removeAppData(package.key);
    await _scan(<_Job>[_Job(package)]);
  }

  Future<bool> clearResults() async {
    if (isAnalyzing) return false;
    await StorageService.clearCache();
    _states.clear();
    _changed(immediate: true);
    return true;
  }

  Future<void> _scan(List<_Job> requested) async {
    final List<_Job> jobs = <_Job>[
      for (final _Job job in requested)
        if (_inFlight.add(job.package.key)) job,
    ];
    if (jobs.isEmpty) return;

    _activeRuns++;
    _runTotal += jobs.length;
    for (final _Job job in jobs) {
      if (!job.probeOnly) _states.remove(job.package.key);
    }
    _changed(immediate: true);

    final Queue<_Job> queue = Queue<_Job>.of(jobs);
    final List<Future<void>> probing = <Future<void>>[];

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final _Job job = queue.removeFirst();
        final AppCredentials? known = job.probeOnly
            ? _states[job.package.key]?.credentials
            : null;
        final AppCredentials creds = known ?? await _analyzeApk(job.package);

        if (creds.error == null && creds.probableServices.isNotEmpty) {
          probing.add(_probe(job.package, creds));
        } else {
          _finish(job.package, creds, const <Finding>[]);
        }
      }
    }

    try {
      await Future.wait(<Future<void>>[
        for (int i = 0; i < math.min(_apkWorkers, jobs.length); i++) worker(),
      ]);
      await Future.wait(probing);
    } finally {
      _activeRuns--;
      if (_activeRuns == 0) {
        _runTotal = 0;
        _runDone = 0;
      }
      unawaited(StorageService.flush());
      _changed(immediate: true);
    }
  }

  Future<AppCredentials> _analyzeApk(PackageInfo package) async {
    _states[package.key] = const AppAnalysisState(isAnalyzingApk: true);
    _changed();

    final String? apkPath = package.installerPath;
    if (apkPath == null || apkPath.isEmpty) {
      return const AppCredentials.error('No APK path');
    }
    return ApkAnalyzer.analyzeApk(apkPath);
  }

  Future<void> _probe(PackageInfo package, AppCredentials creds) {
    return _netGate.run(() async {
      _states[package.key] = AppAnalysisState(
        credentials: creds,
        isChecking: true,
      );
      _changed();

      List<Finding> findings;
      try {
        findings = await LeakProbes.run(creds);
      } catch (_) {
        findings = const <Finding>[];
      }
      _finish(package, creds, findings);
    });
  }

  void _finish(
    PackageInfo package,
    AppCredentials creds,
    List<Finding> findings,
  ) {
    _states[package.key] = AppAnalysisState(
      credentials: creds,
      findings: findings,
    );
    _inFlight.remove(package.key);
    _runDone++;

    StorageService.saveAppData(
      CachedAppData(
        packageId: package.key,
        credentials: creds,
        findings: findings,
        analyzedAt: DateTime.now(),
        signature: package.signature,
      ),
    );
    _changed();
  }

  // ------------------------------------------------------------ derived data

  void _refreshDerived() {
    if (!_dirty) return;
    _dirty = false;

    final Map<AppFilter, int> counts = <AppFilter, int>{
      for (final AppFilter f in AppFilter.values) f: 0,
    };
    final List<PackageInfo> visible = <PackageInfo>[];
    int exposed = 0;
    int unverified = 0;

    for (final PackageInfo package in _packages) {
      final AppAnalysisState? state = _states[package.key];
      final AppStatus status = state?.status ?? AppStatus.pending;
      final List<String> platforms = state?.platforms ?? const <String>[];

      if (status == AppStatus.exposed) exposed++;
      if (status == AppStatus.unverified) unverified++;

      final bool textMatch =
          _query.isEmpty ||
          package.label.toLowerCase().contains(_query) ||
          package.key.toLowerCase().contains(_query);
      if (!textMatch) continue;

      for (final AppFilter f in AppFilter.values) {
        if (f.matches(status, platforms)) counts[f] = counts[f]! + 1;
      }
      if (_filter.matches(status, platforms)) visible.add(package);
    }

    _visible = visible;
    _counts = counts;
    _summary = ScanSummary(
      total: _packages.length,
      exposed: exposed,
      unverified: unverified,
      isScanning: isAnalyzing,
      runTotal: _runTotal,
      runDone: math.min(_runDone, _runTotal),
    );
  }

  void _changed({bool immediate = false}) {
    _dirty = true;
    if (_disposed) return;
    if (immediate) {
      _notifyTimer?.cancel();
      _notifyTimer = null;
      notifyListeners();
      return;
    }
    _notifyTimer ??= Timer(const Duration(milliseconds: 48), () {
      _notifyTimer = null;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _notifyTimer?.cancel();
    super.dispose();
  }
}
