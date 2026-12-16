import 'package:flutter/material.dart';

/// Die Farben des Skriptorium-Designs. Jede Seite liest sie über `context.skin`.
@immutable
class Skin extends ThemeExtension<Skin> {
  const Skin({
    required this.brightness,
    required this.background,
    required this.panel,
    required this.line,
    required this.sidebar,
    required this.accent,
    required this.onAccent,
    required this.text,
    required this.body,
    required this.muted,
    required this.warnBackground,
    required this.warnLine,
    required this.logoQuer,
    required this.logoHoch,
  });

  final Brightness brightness;
  final Color background;
  final Color panel;
  final Color line;
  final Color sidebar;

  /// Gold im Dunkeln, Braun im Hellen
  final Color accent;
  final Color onAccent;
  final Color text;

  /// Lesetexte wie Beschreibungen
  final Color body;

  /// Nebeninformationen wie Autoren und Zähler
  final Color muted;
  final Color warnBackground;
  final Color warnLine;
  final String logoQuer;
  final String logoHoch;

  static const danger = Color(0xFFB4533A);
  static const ok = Color(0xFF7C9A6E);

  /// Cover behalten im Hellen wie im Dunkeln helle Schrift.
  static const coverText = Color(0xFFF4EEE4);

  static const dark = Skin(
    brightness: Brightness.dark,
    background: Color(0xFF1A130E),
    panel: Color(0xFF241A13),
    line: Color(0xFF3A2A1E),
    sidebar: Color(0xFF140F0B),
    accent: Color(0xFFE2B567),
    onAccent: Color(0xFF1A130E),
    text: Color(0xFFF4EEE4),
    body: Color(0xFFDCCFBD),
    muted: Color(0xFFBBA88F),
    warnBackground: Color(0xFF2A1F12),
    warnLine: Color(0xFF6B4F1E),
    logoQuer: 'assets/logo/logo_quer_gold.png',
    logoHoch: 'assets/logo/logo_hoch_gold.png',
  );

  static final oled = dark.copyWith(
    background: const Color(0xFF000000),
    panel: const Color(0xFF0E0B08),
    line: const Color(0xFF2A2017),
    sidebar: const Color(0xFF000000),
    warnBackground: const Color(0xFF150F08),
  );

  static const light = Skin(
    brightness: Brightness.light,
    background: Color(0xFFF4EEE4),
    panel: Color(0xFFFBF7F0),
    line: Color(0xFFDCCDB6),
    sidebar: Color(0xFFEDE4D6),
    accent: Color(0xFF7A4A1C),
    onAccent: Color(0xFFFBF7F0),
    text: Color(0xFF2A1D14),
    body: Color(0xFF3D2D21),
    muted: Color(0xFF6B5744),
    warnBackground: Color(0xFFF6E9D2),
    warnLine: Color(0xFFD9B98A),
    logoQuer: 'assets/logo/logo_quer_braun.png',
    logoHoch: 'assets/logo/logo_hoch_braun.png',
  );

  @override
  Skin copyWith({
    Color? background,
    Color? panel,
    Color? line,
    Color? sidebar,
    Color? warnBackground,
  }) => Skin(
    brightness: brightness,
    background: background ?? this.background,
    panel: panel ?? this.panel,
    line: line ?? this.line,
    sidebar: sidebar ?? this.sidebar,
    accent: accent,
    onAccent: onAccent,
    text: text,
    body: body,
    muted: muted,
    warnBackground: warnBackground ?? this.warnBackground,
    warnLine: warnLine,
    logoQuer: logoQuer,
    logoHoch: logoHoch,
  );

  // Zwischen den Varianten wird nicht übergeblendet.
  @override
  Skin lerp(Skin? other, double t) => t < .5 || other == null ? this : other;

  ThemeData toTheme() {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      secondary: accent,
      onSecondary: onAccent,
      error: danger,
      onError: Colors.white,
      surface: background,
      onSurface: text,
      surfaceContainerLowest: background,
      surfaceContainerLow: panel,
      surfaceContainer: panel,
      surfaceContainerHigh: panel,
      surfaceContainerHighest: panel,
      outline: line,
      outlineVariant: line,
      onSurfaceVariant: muted,
    );
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Inter',
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: line),
    );
    return base.copyWith(
      scaffoldBackgroundColor: background,
      extensions: [this],
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'Cinzel',
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: text,
        ),
      ),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: background,
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        labelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: muted.withValues(alpha: .7)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          minimumSize: const Size(44, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            fontFamily: 'Inter',
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(44, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          side: BorderSide(color: line),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            fontFamily: 'Inter',
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent),
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: line),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: line),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: text,
        contentTextStyle: TextStyle(color: background, fontFamily: 'Inter'),
        behavior: SnackBarBehavior.floating,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: background,
        selectedColor: accent,
        side: BorderSide(color: line),
        labelStyle: TextStyle(
          color: body,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        secondaryLabelStyle: TextStyle(
          color: onAccent,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        shape: const StadiumBorder(),
        showCheckmark: false,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onAccent : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : line,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: line,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: accent,
        textColor: text,
        minVerticalPadding: 10,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: sidebar,
        indicatorColor: Colors.transparent,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 11,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? accent : muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? accent : muted,
            size: 22,
          ),
        ),
      ),
    );
  }
}

extension SkinContext on BuildContext {
  Skin get skin => Theme.of(this).extension<Skin>()!;
}
