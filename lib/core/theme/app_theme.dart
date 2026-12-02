import 'package:flutter/material.dart';

/// Material themes matching Tempo's palette (`tempo_palette.dart`): the
/// pages draw most colors themselves through `themed`; these cover
/// Material's own widgets (dialogs, menus, dropdowns, pickers, inputs).
class AppTheme {
  static const Color primary = Color(0xFF5A4BE5);
  static const Color background = Color(0xFFF7F8FC);
  static const Color border = Color(0xFFE6E8EF);

  static ThemeData get light => _build(
    brightness: Brightness.light,
    primary: primary,
    background: background,
    surface: Colors.white,
    border: border,
    ink: const Color(0xFF292D3D),
  );

  static ThemeData get dark => _build(
    brightness: Brightness.dark,
    primary: const Color(0xFF8F84F2),
    background: const Color(0xFF121318),
    surface: const Color(0xFF1C1E26),
    border: const Color(0xFF2E3140),
    ink: const Color(0xFFE6E7EC),
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color background,
    required Color surface,
    required Color border,
    required Color ink,
  }) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppTheme.primary,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          surface: surface,
          onSurface: ink,
          // Menus, dropdowns and dialogs use these containers.
          surfaceContainerLowest: surface,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          surfaceContainerHigh: surface,
          surfaceContainerHighest: background,
          outline: border,
          outlineVariant: border,
        );
    final borderSide = BorderSide(color: border);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      dividerColor: border,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          side: borderSide,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dialogTheme: DialogThemeData(backgroundColor: surface),
      popupMenuTheme: PopupMenuThemeData(color: surface),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: borderSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: borderSide,
        ),
      ),
    );
  }
}
