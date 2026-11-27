import 'dart:typed_data';

/// Finds backend credentials and endpoints directly in raw bytes, without
/// first turning each file into a string.
///
/// Scans ASCII/UTF-8 and UTF-16LE (how older `resources.arsc` and binary XML
/// store text) in a single pass. Collects:
///  * Google App IDs    — `\d+:\d+:android:[a-f0-9]+`
///  * Google API keys   — `AIza[0-9A-Za-z_-]{35}`
///  * Realtime DB URLs  — `*.firebaseio.com`, `*.firebasedatabase.app`
///  * Storage buckets   — `*.appspot.com`, `*.firebasestorage.app`
///  * Supabase URLs     — `*.supabase.co`
///  * JWTs              — `eyJ…` (classified later as anon / service_role)
///  * Supabase keys     — `sb_publishable_…`, `sb_secret_…`
class CredentialScanner {
  final Set<String> appIds = <String>{};
  final Set<String> apiKeys = <String>{};
  final Set<String> realtimeDbUrls = <String>{};
  final Set<String> storageBuckets = <String>{};
  final Set<String> supabaseUrls = <String>{};
  final Set<String> jwts = <String>{};
  final Set<String> supabaseKeys = <String>{};

  bool get hasFirebasePair => appIds.isNotEmpty && apiKeys.isNotEmpty;

  // ":android:" lower-cased, used to anchor App IDs.
  static const List<int> _androidMarker = <int>[
    0x3A, 0x61, 0x6E, 0x64, 0x72, 0x6F, 0x69, 0x64, 0x3A, //
  ];
  static const int _apiKeyBodyLength = 35;

  // Host suffixes, lower-case ASCII. The byte after the leading '.' (f/a/s)
  // picks which to try, so the hot loop stays cheap.
  static const List<int> _sfxFirebaseio = <int>[
    0x2E, 0x66, 0x69, 0x72, 0x65, 0x62, 0x61, 0x73, 0x65, 0x69, 0x6F, //
    0x2E, 0x63, 0x6F, 0x6D, // .firebaseio.com
  ];
  static const List<int> _sfxFirebaseDb = <int>[
    0x2E, 0x66, 0x69, 0x72, 0x65, 0x62, 0x61, 0x73, 0x65, 0x64, 0x61, 0x74,
    0x61,
    0x62,
    0x61,
    0x73,
    0x65,
    0x2E,
    0x61,
    0x70,
    0x70, // .firebasedatabase.app
  ];
  static const List<int> _sfxFirebaseStorage = <int>[
    0x2E, 0x66, 0x69, 0x72, 0x65, 0x62, 0x61, 0x73, 0x65, 0x73, 0x74, 0x6F,
    0x72, 0x61, 0x67, 0x65, 0x2E, 0x61, 0x70, 0x70, // .firebasestorage.app
  ];
  static const List<int> _sfxAppspot = <int>[
    0x2E, 0x61, 0x70, 0x70, 0x73, 0x70, 0x6F, 0x74, 0x2E, 0x63, 0x6F, 0x6D,
    // .appspot.com
  ];
  static const List<int> _sfxSupabase = <int>[
    0x2E, 0x73, 0x75, 0x70, 0x61, 0x62, 0x61, 0x73, 0x65, 0x2E, 0x63, 0x6F,
    // .supabase.co
  ];
  static const List<int> _jwtStart = <int>[0x65, 0x79, 0x4A]; // eyJ
  static const List<int> _sbPublishable = <int>[
    0x73, 0x62, 0x5F, 0x70, 0x75, 0x62, 0x6C, 0x69, 0x73, 0x68, 0x61, 0x62,
    0x6C, 0x65, 0x5F, // sb_publishable_
  ];
  static const List<int> _sbSecret = <int>[
    0x73, 0x62, 0x5F, 0x73, 0x65, 0x63, 0x72, 0x65, 0x74, 0x5F, // sb_secret_
  ];

  void scan(Uint8List b) {
    final int n = b.length;
    for (int i = 0; i < n; i++) {
      final int c = b[i];
      // Pick the stride: 1 for ASCII, 2 when the next byte is a UTF-16 zero.
      switch (c) {
        case 0x41: // 'A' — API key "AIza"
          if (_isAscii(b, i, const <int>[0x41, 0x49, 0x7A, 0x61])) {
            _readApiKey(b, i, 1);
          } else if (_isUtf16(b, i, const <int>[0x41, 0x49, 0x7A, 0x61])) {
            _readApiKey(b, i, 2);
          }
        case 0x3A: // ':' — App ID ":android:"
          if (i + 1 < n && b[i + 1] != 0) {
            if (_isAscii(b, i, _androidMarker)) _readAppId(b, i, 1);
          } else if (_isUtf16(b, i, _androidMarker)) {
            _readAppId(b, i, 2);
          }
        case 0x2E: // '.' — host suffix
          _tryHost(b, i, i + 1 < n && b[i + 1] == 0 ? 2 : 1);
        case 0x65: // 'e' — JWT "eyJ"
          if (_isAscii(b, i, _jwtStart)) {
            _readToken(b, i, 1, isBase64Url: true, dest: jwts, maxLen: 3072);
          } else if (_isUtf16(b, i, _jwtStart)) {
            _readToken(b, i, 2, isBase64Url: true, dest: jwts, maxLen: 3072);
          }
        case 0x73: // 's' — "sb_publishable_" / "sb_secret_"
          _trySupabaseKey(b, i, 1);
          if (i + 1 < n && b[i + 1] == 0) _trySupabaseKey(b, i, 2);
      }
    }
  }

  // --------------------------------------------------------------- App ID / key

  void _readApiKey(Uint8List b, int at, int stride) {
    final int start = at + 4 * stride;
    if (start + _apiKeyBodyLength * stride > b.length) return;
    for (int k = 0; k < _apiKeyBodyLength; k++) {
      final int p = start + k * stride;
      if (!_isKeyChar(b[p])) return;
      if (stride == 2 && b[p + 1] != 0) return;
    }
    apiKeys.add(_read(b, at, 4 + _apiKeyBodyLength, stride));
  }

  void _readAppId(Uint8List b, int at, int stride) {
    int p = at - stride;
    final int projectEnd = p;
    while (p >= 0 && _isDigit(b, p, stride)) {
      p -= stride;
    }
    if (p == projectEnd) return;
    if (p < 0 || b[p] != 0x3A || (stride == 2 && b[p + 1] != 0)) return;
    p -= stride;
    final int versionEnd = p;
    while (p >= 0 && _isDigit(b, p, stride)) {
      p -= stride;
    }
    if (p == versionEnd) return;
    final int start = p + stride;

    int q = at + _androidMarker.length * stride;
    final int tailStart = q;
    while (q + (stride == 2 ? 1 : 0) < b.length && _isHex(b, q, stride)) {
      q += stride;
    }
    if (q == tailStart) return;
    appIds.add(_read(b, start, (q - start) ~/ stride, stride));
  }

  // ------------------------------------------------------------------- hosts

  void _tryHost(Uint8List b, int at, int stride) {
    final int next = at + stride;
    if (next >= b.length) return;
    final int ch = b[next];
    List<int>? suffix;
    Set<String>? dest;
    bool asUrl = false;
    if (ch == 0x66) {
      // f: firebaseio / firebasedatabase / firebasestorage
      if (_matches(b, at, _sfxFirebaseio, stride)) {
        suffix = _sfxFirebaseio;
        dest = realtimeDbUrls;
        asUrl = true;
      } else if (_matches(b, at, _sfxFirebaseDb, stride)) {
        suffix = _sfxFirebaseDb;
        dest = realtimeDbUrls;
        asUrl = true;
      } else if (_matches(b, at, _sfxFirebaseStorage, stride)) {
        suffix = _sfxFirebaseStorage;
        dest = storageBuckets;
      }
    } else if (ch == 0x61) {
      if (_matches(b, at, _sfxAppspot, stride)) {
        suffix = _sfxAppspot;
        dest = storageBuckets;
      }
    } else if (ch == 0x73) {
      if (_matches(b, at, _sfxSupabase, stride)) {
        suffix = _sfxSupabase;
        dest = supabaseUrls;
        asUrl = true;
      }
    }
    if (suffix == null || dest == null) return;

    // Walk back over the host labels (letters, digits, '-', '.').
    int p = at - stride;
    while (p >= 0 && _isHostChar(b, p, stride)) {
      p -= stride;
    }
    final int hostStart = p + stride;
    if (hostStart >= at) return; // a suffix with nothing in front of it
    final int end = at + suffix.length * stride;
    final String host = _read(
      b,
      hostStart,
      (end - hostStart) ~/ stride,
      stride,
    );
    dest.add(asUrl ? 'https://$host' : host);
  }

  // ------------------------------------------------------------ tokens / keys

  void _trySupabaseKey(Uint8List b, int at, int stride) {
    if (_matches(b, at, _sbPublishable, stride)) {
      _readToken(b, at, stride, isBase64Url: false, dest: supabaseKeys);
    } else if (_matches(b, at, _sbSecret, stride)) {
      _readToken(b, at, stride, isBase64Url: false, dest: supabaseKeys);
    }
  }

  /// Reads a maximal token starting at [at]. For base64url tokens (JWTs) '.'
  /// separators are allowed; the token is kept only if it has 2 dots.
  void _readToken(
    Uint8List b,
    int at,
    int stride, {
    required bool isBase64Url,
    required Set<String> dest,
    int maxLen = 256,
  }) {
    int p = at;
    int chars = 0;
    int dots = 0;
    while (p + (stride == 2 ? 1 : 0) < b.length && chars < maxLen) {
      final int ch = b[p];
      final bool dot = isBase64Url && ch == 0x2E;
      if (!dot && !(isBase64Url ? _isKeyChar(ch) : _isTokenChar(ch))) break;
      if (stride == 2 && b[p + 1] != 0) break;
      if (dot) dots++;
      p += stride;
      chars++;
    }
    if (isBase64Url && dots != 2) return;
    final String token = _read(b, at, chars, stride);
    // Trim a trailing dot that slipped in (e.g. "eyJ....").
    dest.add(
      token.endsWith('.') ? token.substring(0, token.length - 1) : token,
    );
  }

  // ---------------------------------------------------------------- matching

  static bool _isAscii(Uint8List b, int at, List<int> pattern) {
    if (at + pattern.length > b.length) return false;
    for (int k = 0; k < pattern.length; k++) {
      if (b[at + k] != pattern[k]) return false;
    }
    return true;
  }

  static bool _isUtf16(Uint8List b, int at, List<int> pattern) {
    if (at + pattern.length * 2 > b.length) return false;
    for (int k = 0; k < pattern.length; k++) {
      if (b[at + k * 2] != pattern[k] || b[at + k * 2 + 1] != 0) return false;
    }
    return true;
  }

  static bool _matches(Uint8List b, int at, List<int> pattern, int stride) =>
      stride == 1 ? _isAscii(b, at, pattern) : _isUtf16(b, at, pattern);

  static bool _isDigit(Uint8List b, int p, int stride) {
    final int c = b[p];
    if (c < 0x30 || c > 0x39) return false;
    return stride == 1 || (p + 1 < b.length && b[p + 1] == 0);
  }

  static bool _isHex(Uint8List b, int p, int stride) {
    final int c = b[p];
    final bool hex =
        (c >= 0x30 && c <= 0x39) ||
        (c >= 0x61 && c <= 0x66) ||
        (c >= 0x41 && c <= 0x46);
    if (!hex) return false;
    return stride == 1 || b[p + 1] == 0;
  }

  static bool _isHostChar(Uint8List b, int p, int stride) {
    final int c = b[p];
    final bool ok =
        (c >= 0x61 && c <= 0x7A) ||
        (c >= 0x41 && c <= 0x5A) ||
        (c >= 0x30 && c <= 0x39) ||
        c == 0x2D ||
        c == 0x2E;
    if (!ok) return false;
    return stride == 1 || (p + 1 < b.length && b[p + 1] == 0);
  }

  static bool _isKeyChar(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      c == 0x5F ||
      c == 0x2D;

  static bool _isTokenChar(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      c == 0x5F;

  static String _read(Uint8List b, int start, int chars, int stride) {
    if (stride == 1) return String.fromCharCodes(b, start, start + chars);
    final Uint8List out = Uint8List(chars);
    for (int k = 0; k < chars; k++) {
      out[k] = b[start + k * stride];
    }
    return String.fromCharCodes(out);
  }
}
