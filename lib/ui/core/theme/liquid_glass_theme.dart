import 'package:flutter/material.dart';

/// Refined Obsidian-Platinum Liquid Glass Palette (Zero loud neon AI slop).
/// Uses deep matte obsidian surfaces, brushed platinum-silver borders, and restrained ice-blue accents.
class LiquidGlassColors {
  static const Color obsidianBlack = Color(0xFF06070A);
  static const Color obsidianSurface = Color(0xFF10131C);
  static const Color deepSapphire = Color(0xFF0C0F16);
  static const Color slateSurface = Color(0xFF141822);

  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color pearlWhite = Color(0xFFF2F4F8);
  static const Color softSilver = Color(0xFFB4BDCB);
  static const Color smokySilver = Color(0xFF778091);

  static const Color cyanPrism = Color(0xFF7CB9FF); // Restrained sapphire-ice accent
  static const Color violetGlow = Color(0xFF6B7CFF);
  static const Color emeraldBonus = Color(0xFF4ADE80);
  static const Color amberKey = Color(0xFFE9C46A); // Warm brushed gold for key pass
  static const Color roseAlert = Color(0xFFFB7185);

  static const Color glassCard = Color(0x8811151F);
  static const Color glassElevated = Color(0xB2181E2C);
  static const Color glassDock = Color(0xCC0A0D14);
  static const Color borderSubtle = Color(0x1EFFFFFF);
  static const Color borderSpecular = Color(0x42FFFFFF);
}

ThemeData buildLiquidGlassTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: LiquidGlassColors.obsidianBlack,
    colorScheme: const ColorScheme.dark(
      primary: LiquidGlassColors.cyanPrism,
      secondary: LiquidGlassColors.amberKey,
      surface: LiquidGlassColors.deepSapphire,
      onPrimary: LiquidGlassColors.obsidianBlack,
      onSurface: LiquidGlassColors.pearlWhite,
    ),
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: LiquidGlassColors.pureWhite,
    ),
  );
}
