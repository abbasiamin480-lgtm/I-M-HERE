import 'package:material_ui/material_ui.dart';

class HorrorColors {
  HorrorColors._();

  static const Color pitchBlack = Color(0xFF08090C);
  static const Color darkSlate = Color(0xFF14161F);
  static const Color bloodCrimson = Color(0xFFB30000);
  static const Color glowingEmber = Color(0xFFFF3B30);
  static const Color flashlightAmber = Color(0xFFFFD580);

  static const Color boneWhite = Color(0xFFE6E1D6);
  static const Color ashGrey = Color(0xFF8C92A4);
  static const Color slateBorder = Color(0xFF262A3B);
}

class CharacterColorOption {
  const CharacterColorOption({
    required this.name,
    required this.colorValue,
  });

  final String name;
  final int colorValue;

  Color get color => Color(colorValue);
}

class HorrorPalette {
  HorrorPalette._();

  static const String displayFont = 'Creepster';
  static const String hudFont = 'SpecialElite';

  static const List<CharacterColorOption> characterColors = [
    CharacterColorOption(name: 'Ember', colorValue: 0xFFFF3B30),
    CharacterColorOption(name: 'Amber', colorValue: 0xFFFFD580),
    CharacterColorOption(name: 'Crimson', colorValue: 0xFFB30000),
    CharacterColorOption(name: 'Spectral', colorValue: 0xFF5CE1E6),
    CharacterColorOption(name: 'Plague', colorValue: 0xFF7ED957),
    CharacterColorOption(name: 'Wraith', colorValue: 0xFFC084FC),
  ];

  static ThemeData buildTheme() {
    const colorScheme = ColorScheme.dark(
      primary: HorrorColors.bloodCrimson,
      secondary: HorrorColors.flashlightAmber,
      tertiary: HorrorColors.glowingEmber,
      surface: HorrorColors.darkSlate,
      error: HorrorColors.glowingEmber,
      onPrimary: HorrorColors.boneWhite,
      onSecondary: HorrorColors.pitchBlack,
      onSurface: HorrorColors.boneWhite,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: HorrorColors.pitchBlack,
      fontFamily: hudFont,
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontFamily: displayFont,
          color: HorrorColors.glowingEmber,
          letterSpacing: 2.5,
        ),
        headlineMedium: TextStyle(
          fontFamily: displayFont,
          color: HorrorColors.boneWhite,
          letterSpacing: 1.8,
        ),
        titleMedium: TextStyle(
          fontFamily: hudFont,
          color: HorrorColors.boneWhite,
          fontWeight: FontWeight.bold,
        ),
        bodyMedium: TextStyle(
          fontFamily: hudFont,
          color: HorrorColors.boneWhite,
        ),
        bodySmall: TextStyle(
          fontFamily: hudFont,
          color: HorrorColors.ashGrey,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: HorrorColors.pitchBlack.withValues(alpha: 0.8),
        hintStyle: const TextStyle(color: HorrorColors.ashGrey),
        labelStyle: const TextStyle(color: HorrorColors.flashlightAmber),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(
            color: HorrorColors.slateBorder,
            width: 1.5,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(
            color: HorrorColors.flashlightAmber,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(
            color: HorrorColors.glowingEmber,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
