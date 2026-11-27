import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:keyhole/src/services/credentials.dart';
import 'package:keyhole/src/services/finding.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One app's saved scan: the credentials found in its APK and the findings
/// from probing them.
class CachedAppData {
  const CachedAppData({
    required this.packageId,
    required this.credentials,
    required this.findings,
    required this.analyzedAt,
    this.signature,
  });

  final String packageId;
  final AppCredentials credentials;
  final List<Finding> findings;
  final DateTime analyzedAt;

  /// Identifies the APK that was scanned (version + size), so an updated app
  /// is scanned again. Null for entries saved before this was tracked.
  final String? signature;

  CachedAppData withSignature(String value) => CachedAppData(
    packageId: packageId,
    credentials: credentials,
    findings: findings,
    analyzedAt: analyzedAt,
    signature: value,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'packageId': packageId,
    'credentials': credentials.toJson(),
    'findings': <Map<String, dynamic>>[
      for (final Finding f in findings) f.toJson(),
    ],
    'analyzedAt': analyzedAt.toIso8601String(),
    'signature': signature,
  };

  factory CachedAppData.fromJson(Map<String, dynamic> json) {
    return CachedAppData(
      packageId: json['packageId'] as String,
      credentials: AppCredentials.fromJson(
        Map<String, dynamic>.from(json['credentials'] as Map),
      ),
      findings: <Finding>[
        for (final Object? f
            in (json['findings'] as List<dynamic>? ?? const <dynamic>[]))
          if (Finding.fromJson(Map<String, dynamic>.from(f as Map))
              case final Finding finding)
            finding,
      ],
      analyzedAt:
          DateTime.tryParse(json['analyzedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      signature: json['signature'] as String?,
    );
  }
}

/// Scan results, kept in memory and mirrored to one JSON file.
///
/// Writes are debounced: a scan of a few hundred apps produces a handful of
/// disk writes instead of re-encoding the whole cache once per app.
class StorageService {
  static const String _fileName = 'scan_cache.json';
  static const Duration _writeDelay = Duration(seconds: 2);

  // Where results lived in earlier versions.
  static const String _legacyPrefsKey = 'analysis_cache';
  static const String _legacyFile = 'analysis_cache.json';

  static final Map<String, CachedAppData> _cache = <String, CachedAppData>{};
  static File? _file;
  static Timer? _writeTimer;
  static Future<void> _writing = Future<void>.value();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    final Directory dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}/$_fileName');

    if (await _file!.exists()) {
      try {
        _decodeInto(await _file!.readAsString());
      } catch (_) {}
    } else {
      // Clean up pre-generalization caches; their shape no longer loads.
      try {
        final File old = File('${dir.path}/$_legacyFile');
        if (await old.exists()) await old.delete();
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.remove(_legacyPrefsKey);
        await prefs.remove('analyzed_packages');
      } catch (_) {}
    }
    _ready = true;
  }

  static void _decodeInto(String source) {
    try {
      final Object? decoded = jsonDecode(source);
      if (decoded is! Map) return;
      for (final MapEntry<dynamic, dynamic> entry in decoded.entries) {
        try {
          _cache['${entry.key}'] = CachedAppData.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        } catch (_) {
          // Skip a damaged entry rather than dropping the whole cache.
        }
      }
    } catch (_) {}
  }

  static Map<String, CachedAppData> get cache => _cache;

  static CachedAppData? getAppData(String packageId) => _cache[packageId];

  static void saveAppData(CachedAppData data) {
    _cache[data.packageId] = data;
    _scheduleWrite();
  }

  static void removeAppData(String packageId) {
    if (_cache.remove(packageId) != null) _scheduleWrite();
  }

  /// Drops entries for apps that are no longer installed.
  static void retainOnly(Set<String> packageIds) {
    final int before = _cache.length;
    _cache.removeWhere((String id, _) => !packageIds.contains(id));
    if (_cache.length != before) _scheduleWrite();
  }

  static Future<void> clearCache() {
    _cache.clear();
    return flush();
  }

  static void _scheduleWrite() {
    _writeTimer ??= Timer(_writeDelay, flush);
  }

  /// Writes pending changes now.
  static Future<void> flush() {
    _writeTimer?.cancel();
    _writeTimer = null;
    final File? file = _file;
    if (file == null) return Future<void>.value();

    final String json = jsonEncode(
      _cache.map(
        (String id, CachedAppData data) =>
            MapEntry<String, dynamic>(id, data.toJson()),
      ),
    );
    // Chain writes so two flushes never interleave, and go through a temp
    // file so a kill mid-write cannot leave half a cache behind.
    return _writing = _writing.then((_) async {
      try {
        final File tmp = File('${file.path}.tmp');
        await tmp.writeAsString(json, flush: true);
        await tmp.rename(file.path);
      } catch (_) {}
    });
  }
}
