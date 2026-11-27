import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

const PageTransitionsTheme _transitions = PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
  },
);

/// Colours for scan verdicts that Material's scheme has no role for.
/// "Exposed" uses the scheme's own error roles.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.firebase,
    required this.onFirebase,
    required this.secure,
    required this.onSecure,
  });

  final Color firebase;
  final Color onFirebase;
  final Color secure;
  final Color onSecure;

  static const StatusColors light = StatusColors(
    firebase: Color(0xFFFFDDB8),
    onFirebase: Color(0xFF5C3A00),
    secure: Color(0xFFBDF0C4),
    onSecure: Color(0xFF0A4A1E),
  );

  static const StatusColors dark = StatusColors(
    firebase: Color(0xFF5E3C00),
    onFirebase: Color(0xFFFFDDB8),
    secure: Color(0xFF0F4F23),
    onSecure: Color(0xFFBDF0C4),
  );

  @override
  StatusColors copyWith() => this;

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    return StatusColors(
      firebase: Color.lerp(firebase, other.firebase, t)!,
      onFirebase: Color.lerp(onFirebase, other.onFirebase, t)!,
      secure: Color.lerp(secure, other.secure, t)!,
      onSecure: Color.lerp(onSecure, other.onSecure, t)!,
    );
  }
}

abstract final class AppTheme {
  static ThemeData light(Color seed) => _build(Brightness.light, seed);
  static ThemeData dark(Color seed) => _build(Brightness.dark, seed);

  static final Map<(Brightness, int), ThemeData> _memo =
      <(Brightness, int), ThemeData>{};

  static ThemeData _build(Brightness brightness, Color seed) {
    return _memo.putIfAbsent((brightness, seed.toARGB32()), () {
      final ColorScheme scheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
        // Fidelity keeps the picked accent recognisable.
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      final ThemeData base = ThemeData(
        colorScheme: scheme,
        brightness: brightness,
        useMaterial3: true,
      );
      final TextTheme text = _textTheme(base.textTheme);

      return base.copyWith(
        textTheme: text,
        scaffoldBackgroundColor: scheme.surface,
        pageTransitionsTheme: _transitions,
        splashFactory: InkSparkle.splashFactory,
        extensions: <ThemeExtension<dynamic>>[
          brightness == Brightness.dark
              ? StatusColors.dark
              : StatusColors.light,
        ],
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.surface,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: brightness == Brightness.dark
                ? Brightness.light
                : Brightness.dark,
            systemNavigationBarColor: Colors.transparent,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: scheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: scheme.surfaceContainerLow,
          showDragHandle: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: scheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(32),
          ),
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: StadiumBorder(),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            shape: const StadiumBorder(),
            textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: const StadiumBorder(),
            textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        dividerTheme: DividerThemeData(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
          space: 1,
        ),
      );
    });
  }

  /// Google Sans Flex — the variable family Material 3 Expressive is built
  /// around — with heavier, tighter display styles for the big numbers.
  static TextTheme _textTheme(TextTheme base) {
    final TextTheme t = GoogleFonts.googleSansFlexTextTheme(base);
    TextStyle? heavy(TextStyle? s, FontWeight w, [double spacing = -0.5]) =>
        s?.copyWith(fontWeight: w, letterSpacing: spacing, height: 1.05);
    return t.copyWith(
      displayLarge: heavy(t.displayLarge, FontWeight.w900, -2),
      displayMedium: heavy(t.displayMedium, FontWeight.w900, -1.5),
      displaySmall: heavy(t.displaySmall, FontWeight.w800, -1),
      headlineLarge: heavy(t.headlineLarge, FontWeight.w800, -0.8),
      headlineMedium: heavy(t.headlineMedium, FontWeight.w800, -0.6),
      headlineSmall: heavy(t.headlineSmall, FontWeight.w700, -0.4),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

/// Fixed-width style for IDs, keys and config values.
const TextStyle mono = TextStyle(fontFamily: 'monospace', height: 1.45);

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  StatusColors get status => Theme.of(this).extension<StatusColors>()!;
}
