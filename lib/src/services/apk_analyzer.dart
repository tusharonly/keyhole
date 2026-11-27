import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:keyhole/src/services/credential_scanner.dart';
import 'package:keyhole/src/services/credentials.dart';

class ApkAnalyzer {
  /// Scans an APK on a background isolate.
  static Future<AppCredentials> analyzeApk(String apkPath) async {
    try {
      return await Isolate.run(() => scanApk(apkPath));
    } catch (e) {
      return AppCredentials.error('Isolate error: $e');
    }
  }

  /// Synchronous scan; runs wherever it is called.
  ///
  /// The APK is read through a file stream and entries are inflated one at a
  /// time, so memory use is bounded by the largest entry rather than by the
  /// size of the APK.
  static AppCredentials scanApk(String apkPath) {
    if (!File(apkPath).existsSync()) {
      return const AppCredentials.error('APK file not found');
    }

    InputFileStream? input;
    try {
      input = InputFileStream(apkPath);
      final Archive archive = ZipDecoder().decodeStream(input);
      final CredentialScanner scanner = CredentialScanner();

      // Flutter ships the same Dart code once per ABI; one copy is enough.
      bool sawDartSnapshot = false;
      for (final ArchiveFile file in archive) {
        if (!file.isFile) continue;
        final String name = file.name.toLowerCase();
        if (!_shouldScan(name)) continue;
        if (name.endsWith('/libapp.so')) {
          if (sawDartSnapshot) continue;
          sawDartSnapshot = true;
        }
        try {
          scanner.scan(file.content);
        } catch (_) {
          // A single unreadable entry should not fail the whole APK.
        } finally {
          file.clear();
        }
      }

      return _toCredentials(scanner);
    } catch (e) {
      return AppCredentials.error('Failed to analyze APK: $e');
    } finally {
      input?.closeSync();
    }
  }

  static AppCredentials _toCredentials(CredentialScanner s) {
    // Firestore needs a project identifier. The REST API accepts the project
    // id (from a bucket/db host) or the project number (from the App ID);
    // the string id is more reliable, so it goes first.
    final Set<String> projects = <String>{};
    for (final String bucket in s.storageBuckets) {
      projects.add(
        _stripSuffix(bucket, const <String>[
          '.appspot.com',
          '.firebasestorage.app',
        ]),
      );
    }
    for (final String url in s.realtimeDbUrls) {
      String host = url.replaceFirst('https://', '');
      host = _stripSuffix(host, const <String>[
        '.firebaseio.com',
        '.firebasedatabase.app',
      ]);
      // Regional DBs look like "<project>.<region>" and default DBs like
      // "<project>-default-rtdb".
      host = host.split('.').first;
      if (host.endsWith('-default-rtdb')) {
        host = host.substring(0, host.length - '-default-rtdb'.length);
      }
      if (host.isNotEmpty) projects.add(host);
    }
    for (final String appId in s.appIds) {
      final List<String> parts = appId.split(':');
      if (parts.length >= 2 && parts[1].isNotEmpty) projects.add(parts[1]);
    }

    // Keep only Supabase-relevant keys.
    final Set<String> supabaseKeys = <String>{
      ...s.supabaseKeys,
      for (final String jwt in s.jwts)
        if (classifyJwtRole(jwt) != null) jwt,
    };

    return AppCredentials(
      googleAppIds: s.appIds.toList(),
      googleApiKeys: s.apiKeys.toList(),
      realtimeDbUrls: s.realtimeDbUrls.toList(),
      storageBuckets: s.storageBuckets.toList(),
      firestoreProjects: projects.toList(),
      supabaseUrls: s.supabaseUrls.toList(),
      supabaseKeys: supabaseKeys.toList(),
    );
  }

  static String _stripSuffix(String value, List<String> suffixes) {
    for (final String suffix in suffixes) {
      if (value.endsWith(suffix)) {
        return value.substring(0, value.length - suffix.length);
      }
    }
    return value;
  }

  /// Returns "anon", "service_role" or "authenticated" for a Supabase JWT, or
  /// null if it isn't one. Only the payload is read; the signature is ignored.
  static String? classifyJwtRole(String jwt) {
    final List<String> parts = jwt.split('.');
    if (parts.length != 3) return null;
    try {
      String payload = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      payload = payload.padRight((payload.length + 3) & ~3, '=');
      final Object? json = jsonDecode(utf8.decode(base64.decode(payload)));
      if (json is! Map) return null;
      final Object? role = json['role'];
      final bool supabase =
          json['iss'] == 'supabase' || json.containsKey('ref');
      if (!supabase) return null;
      if (role == 'anon' || role == 'service_role' || role == 'authenticated') {
        return role as String;
      }
    } catch (_) {}
    return null;
  }

  /// A key that bypasses Row-Level Security. Shipping one in a client is a
  /// critical leak on its own, before any probe.
  static bool isAdminKey(String key) =>
      key.startsWith('sb_secret_') || classifyJwtRole(key) == 'service_role';

  static bool _shouldScan(String name) =>
      name.endsWith('.arsc') ||
      name.endsWith('.xml') ||
      name.endsWith('.json') ||
      name.endsWith('.dex') ||
      name.contains('google-services') ||
      name.contains('firebase') ||
      // Hard-coded config in Flutter and React Native apps.
      name.endsWith('/libapp.so') ||
      name.endsWith('.bundle');
}
