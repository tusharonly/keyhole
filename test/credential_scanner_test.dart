import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keyhole/src/services/apk_analyzer.dart';
import 'package:keyhole/src/services/credential_scanner.dart';
import 'package:keyhole/src/services/credentials.dart';

const String appId = '1:1234567890:android:0a1b2c3d4e5f6789';
const String apiKey = 'AIzaSyA-1234567890abcdefghijklmnopqrstu';

Uint8List ascii(String s) => Uint8List.fromList(latin1.encode(s));

Uint8List utf16(String s) {
  final Uint8List out = Uint8List(s.length * 2);
  for (int i = 0; i < s.length; i++) {
    out[i * 2] = s.codeUnitAt(i);
  }
  return out;
}

/// A JWT with the given role, as Supabase ships it (signature ignored).
String supabaseJwt(String role) {
  String seg(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final String header = seg(<String, dynamic>{'alg': 'HS256', 'typ': 'JWT'});
  final String payload = seg(<String, dynamic>{
    'iss': 'supabase',
    'ref': 'abcdefghijklmnop',
    'role': role,
    'iat': 1,
    'exp': 2,
  });
  return '$header.$payload.c2lnbmF0dXJlX2hlcmU';
}

void main() {
  test('finds App ID and API key in plain and UTF-16 bytes', () {
    final CredentialScanner a = CredentialScanner()
      ..scan(ascii('\x00junk$appId\x00$apiKey\x00'));
    expect(a.appIds, <String>{appId});
    expect(a.apiKeys, <String>{apiKey});

    final CredentialScanner b = CredentialScanner()
      ..scan(utf16('x$appId\u0001$apiKey'));
    expect(b.appIds, <String>{appId});
    expect(b.apiKeys, <String>{apiKey});
  });

  test('finds Firebase hosts and strips them to projects', () {
    final CredentialScanner s = CredentialScanner()
      ..scan(
        ascii(
          '"https://demo-app.firebaseio.com" '
          'proj-default-rtdb.europe-west1.firebasedatabase.app '
          'demo-app.appspot.com other.firebasestorage.app',
        ),
      );
    expect(s.realtimeDbUrls, <String>{
      'https://demo-app.firebaseio.com',
      'https://proj-default-rtdb.europe-west1.firebasedatabase.app',
    });
    expect(s.storageBuckets, <String>{
      'demo-app.appspot.com',
      'other.firebasestorage.app',
    });

    final AppCredentials c = ApkAnalyzer.scanApk(
      _writeApk(<String, List<int>>{
        'resources.arsc': ascii(
          'demo-app.appspot.com https://proj-default-rtdb.firebaseio.com',
        ),
      }),
    );
    expect(c.firestoreProjects, contains('demo-app'));
    expect(c.firestoreProjects, contains('proj'));
  });

  test('finds Supabase URL and classifies keys', () {
    final CredentialScanner s = CredentialScanner()
      ..scan(
        ascii(
          'url=https://abcdefghijklmnop.supabase.co '
          'anon=${supabaseJwt('anon')} '
          'pub=sb_publishable_abc123DEF456 ',
        ),
      );
    expect(s.supabaseUrls, <String>{'https://abcdefghijklmnop.supabase.co'});
    expect(s.jwts, contains(supabaseJwt('anon')));
    expect(s.supabaseKeys, contains('sb_publishable_abc123DEF456'));

    expect(ApkAnalyzer.classifyJwtRole(supabaseJwt('anon')), 'anon');
    expect(
      ApkAnalyzer.classifyJwtRole(supabaseJwt('service_role')),
      'service_role',
    );
    expect(ApkAnalyzer.isAdminKey(supabaseJwt('service_role')), isTrue);
    expect(ApkAnalyzer.isAdminKey(supabaseJwt('anon')), isFalse);
    expect(ApkAnalyzer.isAdminKey('sb_secret_xyz'), isTrue);
    // A random JWT that isn't Supabase is ignored.
    expect(ApkAnalyzer.classifyJwtRole('eyJhbGc.eyJhIjoxfQ.sig'), isNull);
  });

  test('ignores near misses', () {
    final CredentialScanner s = CredentialScanner()
      ..scan(
        ascii(
          'AIzaTooShort :android:abc 1::android:ff 1:2:ios:abcdef '
          '.firebaseio.co notsupabase.com .supabase.org sb_other_key',
        ),
      )
      ..scan(Uint8List(0));
    expect(s.appIds, isEmpty);
    expect(s.apiKeys, isEmpty);
    expect(s.realtimeDbUrls, isEmpty);
    expect(s.supabaseUrls, isEmpty);
    expect(s.supabaseKeys, isEmpty);
  });

  group('scanApk', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('keyhole_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    String writeApk(Map<String, List<int>> files) {
      final Archive archive = Archive();
      files.forEach((String name, List<int> bytes) {
        archive.addFile(ArchiveFile.bytes(name, bytes));
      });
      final String path = '${dir.path}/app.apk';
      File(path).writeAsBytesSync(ZipEncoder().encode(archive));
      return path;
    }

    test('reads credentials across resources and code', () {
      final AppCredentials c = ApkAnalyzer.scanApk(
        writeApk(<String, List<int>>{
          'resources.arsc': ascii('\x00$appId\x00$apiKey\x00'),
          'classes.dex': ascii('\x001:5:android:ffff\x00'),
          'lib/arm64-v8a/libapp.so': ascii('https://x.supabase.co'),
        }),
      );
      expect(c.error, isNull);
      expect(c.hasFirebase, isTrue);
      expect(c.googleAppIds, contains(appId));
      expect(c.googleAppIds, contains('1:5:android:ffff'));
      expect(c.googleApiKeys, <String>[apiKey]);
      expect(c.supabaseUrls, <String>['https://x.supabase.co']);
    });

    test('reports an app with no backend', () {
      final AppCredentials c = ApkAnalyzer.scanApk(
        writeApk(<String, List<int>>{'classes.dex': ascii('hello world')}),
      );
      expect(c.error, isNull);
      expect(c.hasBackend, isFalse);
    });

    test('reports a missing or broken file as an error', () {
      expect(ApkAnalyzer.scanApk('${dir.path}/nope.apk').error, isNotNull);
      final String bad = '${dir.path}/bad.apk';
      File(bad).writeAsStringSync('not a zip');
      expect(ApkAnalyzer.scanApk(bad).hasBackend, isFalse);
    });
  });
}

String _writeApk(Map<String, List<int>> files) {
  final Directory dir = Directory.systemTemp.createTempSync('keyhole_apk');
  final Archive archive = Archive();
  files.forEach((String name, List<int> bytes) {
    archive.addFile(ArchiveFile.bytes(name, bytes));
  });
  final String path = '${dir.path}/app.apk';
  File(path).writeAsBytesSync(ZipEncoder().encode(archive));
  return path;
}
