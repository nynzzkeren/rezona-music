import 'package:flutter/material.dart';

class LiquidGlassColors {
  static const Color obsidianBlack = Color(0xFF07090E);
  static const Color deepSapphire = Color(0xFF0F1420);
  static const Color slateSurface = Color(0xFF171E2E);

  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color pearlWhite = Color(0xFFF4F7FC);
  static const Color softSilver = Color(0xFFC5CFE0);
  static const Color smokySilver = Color(0xFF8A94A8);

  static const Color cyanPrism = Color(0xFF70D6FF);
  static const Color violetGlow = Color(0xFF9C7CFF);
  static const Color emeraldBonus = Color(0xFF56F0A0);
  static const Color amberKey = Color(0xFFFFCF6E);

  static const Color glassCard = Color(0x78141A28);
  static const Color glassElevated = Color(0x961C2436);
  static const Color glassDock = Color(0xB80A0D16);
  static const Color borderSubtle = Color(0x24FFFFFF);
  static const Color borderSpecular = Color(0x52FFFFFF);
}

ThemeData buildLiquidGlassTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: LiquidGlassColors.obsidianBlack,
    colorScheme: const ColorScheme.dark(
      primary: LiquidGlassColors.cyanPrism,
      secondary: LiquidGlassColors.violetGlow,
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
