import 'package:keyhole/src/services/finding.dart';

/// Everything extracted from one APK that a backend probe might need.
///
/// All of these are shipped inside the app and are public by design — the
/// app itself sends them on every launch. Whether they expose anything
/// depends entirely on server-side configuration.
class AppCredentials {
  const AppCredentials({
    this.googleAppIds = const <String>[],
    this.googleApiKeys = const <String>[],
    this.realtimeDbUrls = const <String>[],
    this.storageBuckets = const <String>[],
    this.firestoreProjects = const <String>[],
    this.supabaseUrls = const <String>[],
    this.supabaseKeys = const <String>[],
    this.error,
  });

  const AppCredentials.error(String message)
    : googleAppIds = const <String>[],
      googleApiKeys = const <String>[],
      realtimeDbUrls = const <String>[],
      storageBuckets = const <String>[],
      firestoreProjects = const <String>[],
      supabaseUrls = const <String>[],
      supabaseKeys = const <String>[],
      error = message;

  final List<String> googleAppIds;
  final List<String> googleApiKeys;

  /// Realtime Database endpoints (`https://<name>.firebaseio.com` and the
  /// regional `…firebasedatabase.app`).
  final List<String> realtimeDbUrls;

  /// Cloud Storage buckets (`<project>.appspot.com` / `…firebasestorage.app`).
  final List<String> storageBuckets;

  /// Firebase project identifiers for Firestore. Derived from the hosts above
  /// plus the project number in the App ID, most specific first.
  final List<String> firestoreProjects;

  final List<String> supabaseUrls;

  /// Supabase keys: legacy anon/service_role JWTs and the newer
  /// `sb_publishable_…` / `sb_secret_…` keys.
  final List<String> supabaseKeys;

  final String? error;

  bool get hasFirebase =>
      googleApiKeys.isNotEmpty ||
      realtimeDbUrls.isNotEmpty ||
      storageBuckets.isNotEmpty ||
      firestoreProjects.isNotEmpty;

  bool get hasSupabase => supabaseUrls.isNotEmpty && supabaseKeys.isNotEmpty;

  bool get hasBackend => hasFirebase || hasSupabase;

  /// Which platforms were detected, for the tile pills.
  List<String> get platforms => <String>[
    if (hasFirebase) 'Firebase',
    if (hasSupabase) 'Supabase',
  ];

  /// The services that have enough inputs to actually be probed. When this is
  /// empty but [hasBackend] is true, there is a backend we can't fully check.
  Set<LeakService> get probableServices => <LeakService>{
    if (googleAppIds.isNotEmpty && googleApiKeys.isNotEmpty)
      LeakService.remoteConfig,
    if (realtimeDbUrls.isNotEmpty) LeakService.realtimeDatabase,
    if (firestoreProjects.isNotEmpty && googleApiKeys.isNotEmpty)
      LeakService.firestore,
    if (storageBuckets.isNotEmpty) LeakService.cloudStorage,
    if (hasSupabase) LeakService.supabase,
  };

  Map<String, dynamic> toJson() => <String, dynamic>{
    'googleAppIds': googleAppIds,
    'googleApiKeys': googleApiKeys,
    'realtimeDbUrls': realtimeDbUrls,
    'storageBuckets': storageBuckets,
    'firestoreProjects': firestoreProjects,
    'supabaseUrls': supabaseUrls,
    'supabaseKeys': supabaseKeys,
    'error': error,
  };

  factory AppCredentials.fromJson(Map<String, dynamic> json) {
    List<String> list(String key) => List<String>.from(
      json[key] as List<dynamic>? ?? const <dynamic>[],
    );
    final String? error = json['error'] as String?;
    if (error != null) return AppCredentials.error(error);
    return AppCredentials(
      googleAppIds: list('googleAppIds'),
      googleApiKeys: list('googleApiKeys'),
      realtimeDbUrls: list('realtimeDbUrls'),
      storageBuckets: list('storageBuckets'),
      firestoreProjects: list('firestoreProjects'),
      supabaseUrls: list('supabaseUrls'),
      supabaseKeys: list('supabaseKeys'),
    );
  }
}
