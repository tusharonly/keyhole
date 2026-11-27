import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keyhole/src/providers/analysis_provider.dart';
import 'package:keyhole/src/services/credentials.dart';
import 'package:keyhole/src/services/finding.dart';
import 'package:keyhole/src/services/probes.dart';

AppCredentials firebase({
  List<String> appIds = const <String>['1:111:android:aa'],
  List<String> apiKeys = const <String>['k1'],
  List<String> rtdb = const <String>[],
  List<String> buckets = const <String>[],
  List<String> projects = const <String>[],
}) => AppCredentials(
  googleAppIds: appIds,
  googleApiKeys: apiKeys,
  realtimeDbUrls: rtdb,
  storageBuckets: buckets,
  firestoreProjects: projects,
);

Finding? only(List<Finding> findings, LeakService service) {
  for (final Finding f in findings) {
    if (f.service == service) return f;
  }
  return null;
}

void main() {
  tearDown(() => LeakProbes.client = http.Client());

  test('Remote Config: 200 with entries is exposed', () async {
    LeakProbes.client = MockClient((http.Request r) async {
      expect(r.url.host, 'firebaseremoteconfig.googleapis.com');
      return http.Response(
        jsonEncode(<String, Object>{
          'entries': <String, String>{'flag': 'true', 'cfg': '{"a":1}'},
        }),
        200,
      );
    });
    final List<Finding> f = await LeakProbes.run(firebase());
    final Finding rc = only(f, LeakService.remoteConfig)!;
    expect(rc.isExposed, isTrue);
    expect(rc.sample, <String, dynamic>{
      'flag': true,
      'cfg': <String, dynamic>{'a': 1},
    });
  });

  test('Remote Config: 403 is secure, network error is unverified', () async {
    LeakProbes.client = MockClient((_) async => http.Response('{}', 403));
    expect(
      only(await LeakProbes.run(firebase()), LeakService.remoteConfig)!.status,
      FindingStatus.secure,
    );

    LeakProbes.client = MockClient(
      (_) async => throw http.ClientException('offline'),
    );
    expect(
      only(await LeakProbes.run(firebase()), LeakService.remoteConfig)!.status,
      FindingStatus.unverified,
    );
  });

  test('Realtime Database: shallow keys mean exposed', () async {
    LeakProbes.client = MockClient((http.Request r) async {
      expect(r.url.queryParameters['shallow'], 'true');
      return http.Response('{"users":true,"config":true}', 200);
    });
    final Finding f = only(
      await LeakProbes.run(
        firebase(
          rtdb: <String>['https://demo.firebaseio.com'],
          apiKeys: <String>[],
        ),
      ),
      LeakService.realtimeDatabase,
    )!;
    expect(f.isExposed, isTrue);
    expect(f.itemCount, 2);
    expect(f.sample!['keys'], <String>['users', 'config']);
  });

  test('Realtime Database: permission denied is secure', () async {
    LeakProbes.client = MockClient(
      (_) async => http.Response('{"error":"Permission denied"}', 401),
    );
    final Finding f = only(
      await LeakProbes.run(
        firebase(
          rtdb: <String>['https://demo.firebaseio.com'],
          apiKeys: <String>[],
        ),
      ),
      LeakService.realtimeDatabase,
    )!;
    expect(f.status, FindingStatus.secure);
  });

  test('Firestore: listable collections are exposed', () async {
    LeakProbes.client = MockClient((http.Request r) async {
      expect(r.url.path, contains('listCollectionIds'));
      return http.Response('{"collectionIds":["users","orders"]}', 200);
    });
    final Finding f = only(
      await LeakProbes.run(firebase(projects: <String>['proj'])),
      LeakService.firestore,
    )!;
    expect(f.isExposed, isTrue);
    expect(f.sample!['collections'], <String>['users', 'orders']);
  });

  test('Cloud Storage: listable files are exposed, 403 secure', () async {
    LeakProbes.client = MockClient(
      (_) async => http.Response(
        '{"items":[{"name":"a.jpg"},{"name":"b.pdf"}]}',
        200,
      ),
    );
    final Finding f = only(
      await LeakProbes.run(firebase(buckets: <String>['demo.appspot.com'])),
      LeakService.cloudStorage,
    )!;
    expect(f.isExposed, isTrue);
    expect(f.itemCount, 2);

    LeakProbes.client = MockClient((_) async => http.Response('{}', 403));
    expect(
      only(
        await LeakProbes.run(firebase(buckets: <String>['demo.appspot.com'])),
        LeakService.cloudStorage,
      )!.status,
      FindingStatus.secure,
    );
  });

  group('Supabase', () {
    AppCredentials creds(List<String> keys) => AppCredentials(
      supabaseUrls: <String>['https://ref.supabase.co'],
      supabaseKeys: keys,
    );

    test('a service_role key in the client is exposed outright', () async {
      bool called = false;
      LeakProbes.client = MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      });
      final Finding f = only(
        await LeakProbes.run(creds(<String>['sb_secret_abc'])),
        LeakService.supabase,
      )!;
      expect(f.isExposed, isTrue);
      expect(called, isFalse); // no request needed
    });

    test('anon key returning rows means RLS is off', () async {
      LeakProbes.client = MockClient((http.Request r) async {
        if (r.url.path.endsWith('/rest/v1/')) {
          return http.Response('{"definitions":{"profiles":{}}}', 200);
        }
        return http.Response('[{"id":1,"email":"a@b.com"}]', 200);
      });
      final Finding f = only(
        await LeakProbes.run(creds(<String>['anonkey'])),
        LeakService.supabase,
      )!;
      expect(f.isExposed, isTrue);
      expect(f.target, 'profiles');
      expect(f.sample!['row'], <String, dynamic>{'id': 1, 'email': 'a@b.com'});
    });

    test('anon key returning [] means RLS is working', () async {
      LeakProbes.client = MockClient((http.Request r) async {
        if (r.url.path.endsWith('/rest/v1/')) {
          return http.Response('{"definitions":{"profiles":{}}}', 200);
        }
        return http.Response('[]', 200);
      });
      final Finding f = only(
        await LeakProbes.run(creds(<String>['anonkey'])),
        LeakService.supabase,
      )!;
      expect(f.status, FindingStatus.secure);
    });
  });

  group('AppStatus aggregation', () {
    AppAnalysisState withFindings(List<Finding> f) =>
        AppAnalysisState(credentials: firebase(), findings: f);

    test('exposed wins, then unverified, then secure', () {
      expect(
        withFindings(<Finding>[
          const Finding(
            service: LeakService.firestore,
            status: FindingStatus.secure,
          ),
          const Finding(
            service: LeakService.remoteConfig,
            status: FindingStatus.exposed,
          ),
        ]).status,
        AppStatus.exposed,
      );
      expect(
        withFindings(<Finding>[
          const Finding(
            service: LeakService.firestore,
            status: FindingStatus.secure,
          ),
          const Finding(
            service: LeakService.remoteConfig,
            status: FindingStatus.unverified,
          ),
        ]).status,
        AppStatus.unverified,
      );
      expect(
        withFindings(<Finding>[
          const Finding(
            service: LeakService.firestore,
            status: FindingStatus.secure,
          ),
        ]).status,
        AppStatus.secure,
      );
    });

    test('no backend and error are distinct', () {
      expect(
        const AppAnalysisState(
          credentials: AppCredentials(),
          findings: <Finding>[],
        ).status,
        AppStatus.noBackend,
      );
      expect(
        const AppAnalysisState(
          credentials: AppCredentials.error('boom'),
        ).status,
        AppStatus.error,
      );
    });

    test('exposed filter only matches exposed; platform filters by creds', () {
      expect(
        AppFilter.exposed.matches(AppStatus.unverified, const <String>[]),
        isFalse,
      );
      expect(
        AppFilter.exposed.matches(AppStatus.exposed, const <String>[]),
        isTrue,
      );
      expect(
        AppFilter.supabase.matches(AppStatus.secure, const <String>[
          'Supabase',
        ]),
        isTrue,
      );
      expect(
        AppFilter.firebase.matches(AppStatus.secure, const <String>[
          'Supabase',
        ]),
        isFalse,
      );
    });
  });
}
