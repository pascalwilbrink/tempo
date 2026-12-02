import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempo/core/theme/tempo_palette.dart';
import 'package:tempo/core/widgets/tempo_logo.dart';

void main() {
  tearDown(() => TempoPalette.isDark = false);

  Future<Text> wordmark(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: TempoLogo(size: 40))),
    );
    return tester.widget<Text>(find.text('Tempo'));
  }

  testWidgets('shows the mark and the wordmark in the brand navy', (
    tester,
  ) async {
    final text = await wordmark(tester);
    expect(text.style?.color, tempoLogoNavy);
    final mark = tester.getSize(find.byType(TempoMark));
    expect(mark.height, 40);
    expect(mark.width, closeTo(40 * TempoMark.aspectRatio, 0.01));
  });

  testWidgets('turns the navy light in the dark theme', (tester) async {
    TempoPalette.isDark = true;
    final text = await wordmark(tester);
    expect(text.style?.color, const Color(0xFFE6E7EC));
  });
}
