/// The backend services the app knows how to probe, grouped by platform.
enum LeakService {
  remoteConfig(
    'Remote Config',
    'Firebase',
    'https://firebase.google.com/docs/remote-config',
  ),
  realtimeDatabase(
    'Realtime Database',
    'Firebase',
    'https://firebase.google.com/docs/database/security',
  ),
  firestore(
    'Cloud Firestore',
    'Firebase',
    'https://firebase.google.com/docs/firestore/security/get-started',
  ),
  cloudStorage(
    'Cloud Storage',
    'Firebase',
    'https://firebase.google.com/docs/storage/security',
  ),
  supabase(
    'Supabase',
    'Supabase',
    'https://supabase.com/docs/guides/database/postgres/row-level-security',
  );

  const LeakService(this.label, this.platform, this.fixUrl);

  /// Human name, e.g. "Cloud Firestore".
  final String label;

  /// Vendor the service belongs to, e.g. "Firebase". Used for grouping and
  /// the platform pills.
  final String platform;

  /// Where the developer learns how to lock it down.
  final String fixUrl;

  static LeakService? byName(String name) {
    for (final LeakService s in LeakService.values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

enum FindingStatus {
  /// Readable (or writable) by anyone with the app's public credentials.
  exposed,

  /// The service is there, but it refused the unauthenticated request.
  secure,

  /// The check couldn't reach a verdict (offline, timeout, rate limited).
  unverified,

  /// Credentials for this service were found, but something needed to run
  /// the check was missing.
  incomplete,
}

/// The result of probing one service of one app.
class Finding {
  const Finding({
    required this.service,
    required this.status,
    this.target,
    this.sample,
    this.itemCount,
    this.message,
  });

  final LeakService service;
  final FindingStatus status;

  /// What was probed — a database URL, bucket, or table name.
  final String? target;

  /// A small, read-only sample proving the exposure (never the whole dataset):
  /// Remote Config values, top-level DB keys, collection or file names, one
  /// Supabase row. Only set when [status] is [FindingStatus.exposed].
  final Map<String, dynamic>? sample;

  /// How many items the sample stands for (values, keys, rows, files), for the
  /// "· N" labels. Null when not meaningful.
  final int? itemCount;

  /// Short explanation, mainly for unverified/incomplete findings.
  final String? message;

  bool get isExposed => status == FindingStatus.exposed;

  Finding copyWith({FindingStatus? status, Map<String, dynamic>? sample}) =>
      Finding(
        service: service,
        status: status ?? this.status,
        target: target,
        sample: sample ?? this.sample,
        itemCount: itemCount,
        message: message,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'service': service.name,
    'status': status.name,
    'target': target,
    'sample': sample,
    'itemCount': itemCount,
    'message': message,
  };

  static Finding? fromJson(Map<String, dynamic> json) {
    final LeakService? service = LeakService.byName(json['service'] as String);
    if (service == null) return null;
    final FindingStatus status =
        FindingStatus.values.asNameMap()[json['status'] as String? ?? ''] ??
        FindingStatus.unverified;
    return Finding(
      service: service,
      status: status,
      target: json['target'] as String?,
      sample: json['sample'] is Map
          ? Map<String, dynamic>.from(json['sample'] as Map)
          : null,
      itemCount: json['itemCount'] as int?,
      message: json['message'] as String?,
    );
  }
}
