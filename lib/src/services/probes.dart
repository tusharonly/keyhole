import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:keyhole/src/services/apk_analyzer.dart';
import 'package:keyhole/src/services/credentials.dart';
import 'package:keyhole/src/services/finding.dart';

/// Read-only probes that check whether a backend is misconfigured to allow
/// unauthenticated access.
///
/// Every probe is deliberately shallow: it reads one record, one page of
/// names, or a shallow key listing — never the whole dataset — and never
/// writes. The point is to detect an open door, not to walk through it.
class LeakProbes {
  static http.Client _client = http.Client();

  /// Swap the HTTP client (tests).
  static set client(http.Client value) => _client = value;

  static const Duration _timeout = Duration(seconds: 12);

  /// How many of each repeated target to try, to bound request count.
  static const int _maxTargets = 3;
  static const int _maxSupabaseTables = 8;
  static const int _sampleCap = 100;

  /// Runs every applicable probe for [creds] and returns one finding per
  /// detected service that reached a verdict.
  static Future<List<Finding>> run(AppCredentials creds) async {
    final List<Future<Finding?>> jobs = <Future<Finding?>>[];

    if (creds.googleAppIds.isNotEmpty && creds.googleApiKeys.isNotEmpty) {
      jobs.add(_remoteConfig(creds.googleAppIds, creds.googleApiKeys));
    }
    if (creds.realtimeDbUrls.isNotEmpty) {
      jobs.add(_reduceTargets(creds.realtimeDbUrls, _realtimeDatabase));
    }
    if (creds.firestoreProjects.isNotEmpty && creds.googleApiKeys.isNotEmpty) {
      jobs.add(_firestore(creds.firestoreProjects, creds.googleApiKeys.first));
    }
    if (creds.storageBuckets.isNotEmpty) {
      jobs.add(_reduceTargets(creds.storageBuckets, _cloudStorage));
    }
    if (creds.hasSupabase) {
      jobs.add(_supabase(creds.supabaseUrls, creds.supabaseKeys));
    }

    final List<Finding?> results = await Future.wait(jobs);
    return <Finding>[
      for (final Finding? f in results)
        if (f != null) f,
    ];
  }

  // ------------------------------------------------------------ Remote Config

  static Future<Finding?> _remoteConfig(
    List<String> appIds,
    List<String> apiKeys,
  ) async {
    Finding? best;
    for (final String appId in appIds.take(2)) {
      for (final String apiKey in apiKeys.take(2)) {
        final String projectNumber = appId.split(':').elementAt(1);
        final Uri url = Uri.https(
          'firebaseremoteconfig.googleapis.com',
          '/v1/projects/$projectNumber/namespaces/firebase:fetch',
          <String, String>{'key': apiKey},
        );
        final _Response r = await _post(
          url,
          <String, String>{
            'appId': appId,
            'appInstanceId': 'required_but_unused_value',
          },
        );
        if (r.ok) {
          final Map<String, dynamic> entries = _parseRemoteConfig(r.body);
          if (entries.isNotEmpty) {
            return Finding(
              service: LeakService.remoteConfig,
              status: FindingStatus.exposed,
              target: 'projects/$projectNumber',
              sample: entries,
              itemCount: entries.length,
            );
          }
          best = _worst(best, _secure(LeakService.remoteConfig));
        } else if (r.conclusive) {
          best = _worst(best, _secure(LeakService.remoteConfig));
        } else {
          best = _worst(best, _unverified(LeakService.remoteConfig, r.message));
        }
      }
    }
    return best;
  }

  static Map<String, dynamic> _parseRemoteConfig(String body) {
    final Map<String, dynamic> entries = <String, dynamic>{};
    try {
      final Object? data = jsonDecode(body);
      if (data is! Map) return entries;
      final Object? raw = data['entries'];
      if (raw is! Map) return entries;
      for (final MapEntry<dynamic, dynamic> e in raw.entries) {
        Object? value = e.value;
        if (value is String) {
          try {
            value = jsonDecode(value);
          } catch (_) {}
        }
        entries['${e.key}'] = value;
      }
    } catch (_) {}
    return entries;
  }

  // -------------------------------------------------------- Realtime Database

  static Future<Finding?> _realtimeDatabase(String url) async {
    final _Response r = await _get(Uri.parse('$url/.json?shallow=true'));
    if (r.ok) {
      final Object? data = _tryJson(r.body);
      // `shallow=true` returns the top-level keys as `{key: true}`; null means
      // empty or not actually readable, which we don't count as proof.
      if (data is Map && data.isNotEmpty) {
        final List<String> keys = data.keys.map((Object? k) => '$k').toList();
        return Finding(
          service: LeakService.realtimeDatabase,
          status: FindingStatus.exposed,
          target: url,
          sample: <String, dynamic>{'keys': keys.take(_sampleCap).toList()},
          itemCount: keys.length,
        );
      }
      if (data == null) return _unverified(LeakService.realtimeDatabase, null);
      return _exposedScalar(LeakService.realtimeDatabase, url, data);
    }
    if (r.status == 401 || r.status == 403) {
      return _secure(LeakService.realtimeDatabase);
    }
    if (r.status == 404) return null; // database doesn't exist
    return _unverified(LeakService.realtimeDatabase, r.message);
  }

  // ---------------------------------------------------------------- Firestore

  static Future<Finding?> _firestore(
    List<String> projects,
    String apiKey,
  ) async {
    bool sawTransient = false;
    for (final String project in projects.take(3)) {
      final Uri url = Uri.https(
        'firestore.googleapis.com',
        '/v1/projects/$project/databases/(default)/documents:listCollectionIds',
        <String, String>{'key': apiKey},
      );
      final _Response r = await _post(url, <String, dynamic>{'pageSize': 20});
      if (r.ok) {
        final Object? data = _tryJson(r.body);
        final Object? ids = data is Map ? data['collectionIds'] : null;
        if (ids is List && ids.isNotEmpty) {
          return Finding(
            service: LeakService.firestore,
            status: FindingStatus.exposed,
            target: 'projects/$project',
            sample: <String, dynamic>{
              'collections': ids.map((Object? e) => '$e').toList(),
            },
            itemCount: ids.length,
          );
        }
        // Readable but empty — not proof of exposed data.
        return _unverified(LeakService.firestore, null);
      }
      if (r.status == 401 || r.status == 403) {
        return _secure(LeakService.firestore);
      }
      if (r.status == 404 || r.status == 400) continue; // wrong project id
      sawTransient = true;
    }
    return sawTransient ? _unverified(LeakService.firestore, null) : null;
  }

  // ------------------------------------------------------------ Cloud Storage

  static Future<Finding?> _cloudStorage(String bucket) async {
    final Uri url = Uri.https(
      'firebasestorage.googleapis.com',
      '/v0/b/$bucket/o',
      <String, String>{'maxResults': '20'},
    );
    final _Response r = await _get(url);
    if (r.ok) {
      final Object? data = _tryJson(r.body);
      final Object? items = data is Map ? data['items'] : null;
      final Object? prefixes = data is Map ? data['prefixes'] : null;
      final List<String> names = <String>[
        if (items is List)
          for (final Object? it in items)
            if (it is Map && it['name'] != null) '${it['name']}',
        if (prefixes is List)
          for (final Object? p in prefixes) '$p/',
      ];
      if (names.isNotEmpty) {
        return Finding(
          service: LeakService.cloudStorage,
          status: FindingStatus.exposed,
          target: bucket,
          sample: <String, dynamic>{'files': names.take(_sampleCap).toList()},
          itemCount: names.length,
        );
      }
      return _unverified(LeakService.cloudStorage, null);
    }
    if (r.status == 401 || r.status == 403) {
      return _secure(LeakService.cloudStorage);
    }
    if (r.status == 404) return null; // bucket doesn't exist
    return _unverified(LeakService.cloudStorage, r.message);
  }

  // ----------------------------------------------------------------- Supabase

  static Future<Finding?> _supabase(
    List<String> urls,
    List<String> keys,
  ) async {
    // A service_role / secret key in the client bypasses RLS outright — a
    // critical leak on its own, no probe needed.
    for (final String key in keys) {
      if (ApkAnalyzer.isAdminKey(key)) {
        return Finding(
          service: LeakService.supabase,
          status: FindingStatus.exposed,
          target: urls.isNotEmpty ? urls.first : null,
          sample: <String, dynamic>{
            'issue': 'A service_role / secret key is shipped in the app.',
            'impact':
                'It bypasses Row-Level Security — anyone who extracts it has '
                'full read/write access to the database.',
          },
        );
      }
    }

    final String? anon = keys.firstWhere(
      (String k) => !ApkAnalyzer.isAdminKey(k),
      orElse: () => '',
    );
    if (anon == null || anon.isEmpty) return null;

    Finding? best;
    for (final String url in urls.take(2)) {
      final Map<String, String> headers = <String, String>{
        'apikey': anon,
        'Authorization': 'Bearer $anon',
      };
      final _Response root = await _get(
        Uri.parse('$url/rest/v1/'),
        headers: headers,
      );
      if (!root.ok) {
        best = _worst(best, _unverified(LeakService.supabase, root.message));
        continue;
      }
      final List<String> tables = _supabaseTables(root.body);
      if (tables.isEmpty) {
        best = _worst(best, _secure(LeakService.supabase));
        continue;
      }
      bool anyReadable = false;
      for (final String table in tables.take(_maxSupabaseTables)) {
        final _Response r = await _get(
          Uri.parse('$url/rest/v1/$table?select=*&limit=1'),
          headers: headers,
        );
        if (!r.ok) continue;
        final Object? rows = _tryJson(r.body);
        if (rows is List && rows.isNotEmpty) {
          final Object? row = rows.first;
          return Finding(
            service: LeakService.supabase,
            status: FindingStatus.exposed,
            target: table,
            sample: <String, dynamic>{
              'table': table,
              'row': row is Map ? Map<String, dynamic>.from(row) : row,
            },
            itemCount: row is Map ? row.length : 1,
          );
        }
        if (rows is List) anyReadable = true; // 200 [] = RLS blocked rows
      }
      // Tables exist in the API but the anon role returned no rows: RLS works.
      best = _worst(best, _secure(LeakService.supabase));
      if (anyReadable) best = _secure(LeakService.supabase);
    }
    return best;
  }

  static List<String> _supabaseTables(String body) {
    try {
      final Object? data = jsonDecode(body);
      if (data is! Map) return const <String>[];
      final Object? defs = data['definitions'];
      if (defs is Map) {
        return defs.keys.map((Object? k) => '$k').toList();
      }
      final Object? paths = data['paths'];
      if (paths is Map) {
        return <String>[
          for (final Object? k in paths.keys)
            if ('$k'.length > 1 && '$k'.startsWith('/')) '$k'.substring(1),
        ];
      }
    } catch (_) {}
    return const <String>[];
  }

  // ------------------------------------------------------------------ helpers

  static Finding _secure(LeakService s) =>
      Finding(service: s, status: FindingStatus.secure);

  static Finding _unverified(LeakService s, String? message) => Finding(
    service: s,
    status: FindingStatus.unverified,
    message: message,
  );

  static Finding _exposedScalar(LeakService s, String target, Object? value) =>
      Finding(
        service: s,
        status: FindingStatus.exposed,
        target: target,
        sample: <String, dynamic>{'value': value},
      );

  /// Keeps the more alarming of two findings: exposed > secure > unverified.
  static Finding _worst(Finding? a, Finding b) {
    if (a == null) return b;
    int rank(FindingStatus s) => switch (s) {
      FindingStatus.exposed => 3,
      FindingStatus.secure => 2,
      FindingStatus.unverified => 1,
      FindingStatus.incomplete => 0,
    };
    return rank(b.status) > rank(a.status) ? b : a;
  }

  static Future<Finding?> _reduceTargets(
    List<String> targets,
    Future<Finding?> Function(String) probe,
  ) async {
    final List<Finding?> results = await Future.wait(
      targets.take(_maxTargets).map(probe),
    );
    Finding? best;
    for (final Finding? f in results) {
      if (f != null) best = _worst(best, f);
    }
    return best;
  }

  static Object? _tryJson(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static Future<_Response> _get(
    Uri url, {
    Map<String, String>? headers,
  }) async {
    try {
      final http.Response r = await _client
          .get(url, headers: headers)
          .timeout(_timeout);
      return _Response(r.statusCode, r.body);
    } on TimeoutException {
      return const _Response(0, '', 'Timed out');
    } catch (e) {
      return _Response(0, '', '$e');
    }
  }

  static Future<_Response> _post(Uri url, Object body) async {
    try {
      final http.Response r = await _client
          .post(
            url,
            headers: const <String, String>{
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      return _Response(r.statusCode, r.body);
    } on TimeoutException {
      return const _Response(0, '', 'Timed out');
    } catch (e) {
      return _Response(0, '', '$e');
    }
  }
}

class _Response {
  const _Response(this.status, this.body, [this.message]);

  final int status;
  final String body;
  final String? message;

  bool get ok => status == 200;

  /// The server gave a definite "no" (an auth/permission refusal), as opposed
  /// to a transient failure that says nothing about the config.
  bool get conclusive =>
      status == 401 ||
      status == 403 ||
      (status >= 400 && status < 500 && status != 429);
}
