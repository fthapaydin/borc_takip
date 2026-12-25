import 'package:material_ui/material_ui.dart';

/// Defter renkleri. Alacak yeşil, borç hardal; kırmızı yalnızca gecikme ve hata içindir.
/// Metin renkleri kendi zemininde en az 4,5:1 kontrast verir.
class Tones extends ThemeExtension<Tones> {
  const Tones({
    required this.paper,
    required this.sheet,
    required this.rule,
    required this.text,
    required this.muted,
    required this.receivable,
    required this.payable,
    required this.late,
  });

  final Color paper;
  final Color sheet;
  final Color rule;
  final Color text;
  final Color muted;
  final Color receivable;
  final Color payable;
  final Color late;

  static const Tones light = Tones(
    paper: Color(0xFFF2F4F7),
    sheet: Color(0xFFFFFFFF),
    rule: Color(0xFFD3DAE2),
    text: Color(0xFF14213D),
    muted: Color(0xFF55627A),
    receivable: Color(0xFF11664A),
    payable: Color(0xFF805300),
    late: Color(0xFFB3261E),
  );
  static const Tones dark = Tones(
    paper: Color(0xFF0D1320),
    sheet: Color(0xFF151D2D),
    rule: Color(0xFF2B364B),
    text: Color(0xFFE7ECF5),
    muted: Color(0xFF9DAAC0),
    receivable: Color(0xFF62C99D),
    payable: Color(0xFFE2B25F),
    late: Color(0xFFFF9184),
  );

  static Tones of(BuildContext context) => Theme.of(context).extension<Tones>()!;

  @override
  Tones copyWith() => this;
  @override
  Tones lerp(Tones? other, double t) => other == null || t < 0.5 ? this : other;
}

ThemeData buildTheme(Brightness brightness) {
  final Tones ink = brightness == Brightness.dark ? Tones.dark : Tones.light;
  const String family = 'IBMPlexSans';
  final BorderRadius corner = BorderRadius.circular(6);
  final RoundedRectangleBorder shape = RoundedRectangleBorder(borderRadius: corner);
  TextStyle style(double size, FontWeight weight, [Color? color]) =>
      TextStyle(fontFamily: family, fontSize: size, fontWeight: weight, color: color ?? ink.text, height: 1.35, letterSpacing: 0);
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: corner,
    borderSide: BorderSide(color: c, width: w),
  );

  return ThemeData(
    brightness: brightness,
    fontFamily: family,
    colorScheme: ColorScheme.fromSeed(seedColor: ink.text, brightness: brightness).copyWith(
      primary: ink.text,
      onPrimary: ink.sheet,
      secondaryContainer: ink.rule,
      onSecondaryContainer: ink.text,
      surface: ink.sheet,
      onSurface: ink.text,
      onSurfaceVariant: ink.muted,
      outline: ink.rule,
      outlineVariant: ink.rule,
      error: ink.late,
      onError: ink.sheet,
      surfaceTint: Colors.transparent,
    ),
    extensions: <ThemeExtension<dynamic>>[ink],
    scaffoldBackgroundColor: ink.paper,
    dividerTheme: DividerThemeData(color: ink.rule, space: 1, thickness: 1),
    textTheme: TextTheme(
      headlineMedium: style(28, FontWeight.w600).copyWith(height: 1.2),
      headlineSmall: style(22, FontWeight.w600).copyWith(height: 1.25),
      titleMedium: style(16, FontWeight.w600),
      bodyLarge: style(16, FontWeight.w400),
      bodyMedium: style(15, FontWeight.w400),
      bodySmall: style(13, FontWeight.w400, ink.muted),
      labelLarge: style(15, FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: ink.paper,
      foregroundColor: ink.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: style(20, FontWeight.w600),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ink.sheet,
      border: border(ink.rule),
      enabledBorder: border(ink.rule),
      focusedBorder: border(ink.text, 2),
      errorBorder: border(ink.late),
      focusedErrorBorder: border(ink.late, 2),
      labelStyle: style(15, FontWeight.w400, ink.muted),
      errorMaxLines: 3,
      helperMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 50), shape: shape, textStyle: style(16, FontWeight.w600)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        foregroundColor: ink.text,
        side: BorderSide(color: ink.rule),
        textStyle: style(16, FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: ink.text, minimumSize: const Size(48, 48), textStyle: style(15, FontWeight.w600)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: ink.text,
      foregroundColor: ink.sheet,
      elevation: 2,
      shape: shape,
      extendedTextStyle: style(15, FontWeight.w600, ink.sheet),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll<OutlinedBorder>(shape),
        side: WidgetStatePropertyAll<BorderSide>(BorderSide(color: ink.rule)),
        textStyle: WidgetStatePropertyAll<TextStyle>(style(15, FontWeight.w500)),
        backgroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) => s.contains(WidgetState.selected) ? ink.text : ink.sheet),
        foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) => s.contains(WidgetState.selected) ? ink.sheet : ink.text),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: shape,
      side: BorderSide(color: ink.rule),
      backgroundColor: ink.sheet,
      selectedColor: ink.text,
      showCheckmark: false,
      // Düğme yalnızca rengi duruma göre çözer, yazı biçiminin tamamını değil
      labelStyle: style(
        14,
        FontWeight.w500,
        WidgetStateColor.resolveWith((Set<WidgetState> s) => s.contains(WidgetState.selected) ? ink.sheet : ink.text),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ink.sheet,
      indicatorColor: ink.rule,
      indicatorShape: shape,
      height: 68,
      labelTextStyle: WidgetStatePropertyAll<TextStyle>(style(13, FontWeight.w500)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ink.sheet,
      shape: shape,
      titleTextStyle: style(18, FontWeight.w600),
      contentTextStyle: style(15, FontWeight.w400),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: ink.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink.text,
      contentTextStyle: style(15, FontWeight.w500, ink.sheet),
      shape: shape,
    ),
  );
}
