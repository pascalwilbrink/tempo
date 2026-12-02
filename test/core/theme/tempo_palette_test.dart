import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/core/theme/tempo_palette.dart';
import 'package:tempo/features/settings/domain/user_settings.dart';

void main() {
  tearDown(() => TempoPalette.isDark = false);

  test('themed keeps light colors in the light theme', () {
    TempoPalette.isDark = false;
    expect(themed(const Color(0xFF292D3D)), const Color(0xFF292D3D));
    expect(themed(const Color(0xFFFFFFFF)), const Color(0xFFFFFFFF));
  });

  test('themed swaps to the dark counterpart in the dark theme', () {
    TempoPalette.isDark = true;
    expect(themed(const Color(0xFF292D3D)), const Color(0xFFE6E7EC));
    expect(themed(const Color(0xFFFFFFFF)), const Color(0xFF1C1E26));
    expect(themed(const Color(0xFFF7F8FC)), const Color(0xFF121318));
    // No counterpart: unchanged.
    expect(themed(const Color(0xFF00B894)), const Color(0xFF00B894));
  });

  test('every dark counterpart is darker for surfaces, lighter for text', () {
    double lum(int argb) => Color(argb).computeLuminance();
    // Page, card and text: the dark theme flips their brightness.
    expect(lum(0xFF121318), lessThan(lum(0xFFF7F8FC)));
    expect(lum(0xFF1C1E26), lessThan(lum(0xFFFFFFFF)));
    expect(lum(TempoPalette.dark[0xFF292D3D]!), greaterThan(lum(0xFF292D3D)));
  });

  test('the theme preference defaults to light and round-trips', () {
    expect(const UserSettings().theme, ThemePreference.light);
    expect(UserSettings.fromMap(const {}).theme, ThemePreference.light);
    expect(
      UserSettings.fromMap(const {'theme': 'nonsense'}).theme,
      ThemePreference.light,
    );
    for (final theme in ThemePreference.values) {
      final settings = const UserSettings().copyWith(theme: theme);
      expect(UserSettings.fromMap(settings.toMap()).theme, theme);
    }
  });
}
