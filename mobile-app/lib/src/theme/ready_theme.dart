import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class ReadyColors {
  static const canvas = Color(0xFFFFFDF7);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF202735);
  static const secondary = Color(0xFF626B78);
  static const blue = Color(0xFF3678F5);
  static const deepBlue = Color(0xFF2359BC);
  static const selected = Color(0xFFE6EEFF);
  // Established weather surface token from Design Foundation v3.0.
  static const weather = Color(0xFFECF7FF);
  static const edge = Color(0xFFDCE3EC);
  static const lightTrack = Color(0xFFE0E6EF);
  static const green = Color(0xFF42CE7E);
  static const partialAmber = Color(0xFFE9AF48);
  static const error = Color(0xFFE5484D);
}

TextStyle readyHeading(double size, {FontWeight weight = FontWeight.w600}) =>
    GoogleFonts.fredoka(
      fontSize: size,
      fontWeight: weight,
      height: 1.16,
      color: ReadyColors.ink,
    );

TextStyle readyBody(
  double size, {
  Color color = ReadyColors.ink,
  FontWeight weight = FontWeight.w400,
  double height = 1.38,
}) => GoogleFonts.nunitoSans(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

ThemeData readyTheme() {
  final base = GoogleFonts.nunitoSansTextTheme();
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: ReadyColors.canvas,
    colorScheme: ColorScheme.fromSeed(
      seedColor: ReadyColors.deepBlue,
      primary: ReadyColors.deepBlue,
      onPrimary: Colors.white,
      surface: ReadyColors.canvas,
      onSurface: ReadyColors.ink,
    ),
    textTheme: base.apply(
      bodyColor: ReadyColors.ink,
      displayColor: ReadyColors.ink,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ReadyColors.surface,
      hintStyle: readyBody(15, color: ReadyColors.secondary),
      prefixIconColor: ReadyColors.secondary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ReadyColors.edge),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: ReadyColors.deepBlue, width: 2),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: ReadyColors.deepBlue,
      selectionColor: ReadyColors.selected,
    ),
  );
}
