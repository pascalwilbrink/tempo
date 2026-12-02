import 'package:flutter/painting.dart';

/// Tempo's colors for the light and dark theme.
///
/// The UI is written with its light colors (hex values matching the
/// design); [themed] swaps each for its dark counterpart while the dark
/// theme is on. `TempoApp` sets [isDark] and rebuilds the whole app when it
/// changes, so widgets just call [themed] while building. Colors without a
/// dark counterpart (e.g. chart accents) stay as they are.
abstract final class TempoPalette {
  static bool isDark = false;

  /// Light color → dark counterpart.
  static const Map<int, int> dark = {
    // Surfaces and backgrounds.
    0xFFFFFFFF: 0xFF1C1E26, // cards, panels, inputs
    0xFFF7F8FC: 0xFF121318, // page background
    0xFFFAF9FF: 0xFF1F1D2E, // sidebar card
    0xFFF4F5F8: 0xFF252731,
    0xFFF3F3F3: 0xFF2A2A2E,
    0xFFF2F3F6: 0xFF262833,
    0xFFF0F1F5: 0xFF2A2C37,
    0xFFEDEEF3: 0xFF2B2D38,
    0xFFEEF0F4: 0xFF2B2D38, // chart grid
    0xFFEAEAF2: 0xFF2E303C, // progress tracks
    0xFFE8EAF1: 0xFF363948, // expected-hours bars
    // Borders and dividers.
    0xFFE9EAF0: 0xFF2E3140,
    0xFFE6E8EF: 0xFF2E3140,
    0xFFE9E7F5: 0xFF34314A,
    0xFFE4E1FB: 0xFF3A3566,
    0xFFD9D4FB: 0xFF4A4385,
    0xFFC9CCD6: 0xFF4A4E5E,
    0xFFB5B9C6: 0xFF5A5F70,
    0xFFB4B7C2: 0xFF5A5F70,
    0xFFB3AEDF: 0xFF6A63A8,
    // Text.
    0xFF292D3D: 0xFFE6E7EC, // ink
    0xFF20222D: 0xFFE6E7EC,
    0xFF252733: 0xFF3A3D4C, // chart tooltip background
    0xFF858A9A: 0xFF9EA3B3, // muted
    0xFF858A9B: 0xFF9EA3B3,
    0xFF85899A: 0xFF9EA3B3,
    0xFF777D8E: 0xFFA3A8B8,
    0xFF74798A: 0xFFA3A8B8,
    0xFFA0A4B1: 0xFF7D8294, // subtle
    0xFF9A9EAC: 0xFF7D8294,
    0xFF9AA0AE: 0xFF7D8294,
    0xFF9297A7: 0xFF7D8294,
    0xFF6B6B6B: 0xFFA0A0A6,
    // Purple (primary) and its tints.
    0xFF5A4BE5: 0xFF8F84F2,
    0xFF594CE4: 0xFF8F84F2,
    0xFF5548DE: 0xFF8F84F2,
    0xFF6254E8: 0xFF8F84F2,
    0xFF8A7DEA: 0xFF9D92F0,
    0xFFF0EEFF: 0xFF2A2650,
    0xFFF1F0FF: 0xFF2A2650,
    0xFFF0EEFD: 0xFF2A2650,
    0xFFEFEDFF: 0xFF2A2650,
    0xFFF1EFFF: 0xFF2A2650,
    0xFFEEECFD: 0xFF2A2650,
    0xFFE9EAFE: 0xFF2A2650,
    // Red.
    0xFFCE5252: 0xFFE86B6B,
    0xFFB64545: 0xFFE06060,
    0xFFB42318: 0xFFF07060,
    0xFFFCEDED: 0xFF3A2224,
    0xFFFDECEC: 0xFF3A2224,
    0xFFFDEEF4: 0xFF3A2230,
    // Orange.
    0xFFC8742A: 0xFFE39A55,
    0xFFB8662A: 0xFFE08F50,
    0xFFD9822B: 0xFFE89A50,
    0xFFFFF4E8: 0xFF3A2E1E,
    0xFFFFF4E5: 0xFF3A2E1E,
    0xFFFFF1E6: 0xFF3A2E1E,
    0xFFF6DDB0: 0xFF5E4A26, // public holidays on the leave calendar
    // Green.
    0xFF2E8A5A: 0xFF5CC08A,
    0xFF34A36B: 0xFF4CC08A,
    0xFF4F9068: 0xFF6CBF92,
    0xFF5FA27A: 0xFF6CBF92,
    0xFF438B78: 0xFF6CBF92,
    0xFF77B28C: 0xFF7FC49A,
    0xFFEAF6EF: 0xFF1E3328,
    0xFFEAF5EE: 0xFF1E3328,
    0xFFEAF6F1: 0xFF1E3328,
    // Logo.
    0xFF0057F7: 0xFF5C93FF, // logo blue
    0xFF061C42: 0xFFE6E7EC, // logo navy (check, wordmark)
    // Blue.
    0xFF4C6FD8: 0xFF7C9BF0,
    0xFF5682D9: 0xFF7C9BF0,
    0xFF5468C8: 0xFF7C9BF0,
    0xFFEEF3FE: 0xFF1F2A44,
    0xFFEEF1FE: 0xFF1F2A44,
    0xFFEAF1FF: 0xFF1F2A44,
  };
}

/// [light] in the light theme; its dark counterpart in the dark theme.
Color themed(Color light) {
  if (!TempoPalette.isDark) return light;
  final dark = TempoPalette.dark[light.toARGB32()];
  return dark == null ? light : Color(dark);
}
