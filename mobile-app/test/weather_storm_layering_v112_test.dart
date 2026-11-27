import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/widgets/living_illustrations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('storm retains original six rain lanes during both strike windows', () {
    expect(weatherStormRainLanes, orderedEquals([55, 67, 74, 80, 96, 108]));
  });

  test('both lightning assets are one solid yellow shape with a blue outline',
      () async {
    final right = await rootBundle.loadString(
      'assets/illustrations/weather_storm.svg',
    );
    final left = await rootBundle.loadString(
      'assets/illustrations/weather_storm_left.svg',
    );

    for (final svg in [right, left]) {
      // A single, simply outlined polygon. There must not be an extra
      // decorative line or internal blue rain stroke embedded in the SVG.
      expect(RegExp(r'<path\b').allMatches(svg).length, 1);
      expect(svg, contains('fill="#FFD15C"'));
      expect(svg, contains('stroke="#2359BC"'));
      expect(svg, contains('stroke-linejoin="round"'));
      expect(svg, isNot(contains('<line')));
      expect(svg, isNot(contains('stroke-opacity')));
    }
    // The former doubled-back narrow contours caused blue to run across the
    // yellow area even when no raindrop was actually drawn over the SVG.
    expect(right, contains('M99 98 L86 117 H94 L86 137 L110 111 H100 L111 98 Z'));
    expect(left, contains('M56 102 L44 119 H51 L44 134 L67 113 H57 L67 102 Z'));
  });

  testWidgets('living thunderstorm assets build through both strike windows',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(child: LivingWeatherScene(
          condition: WeatherCondition.storm,
          size: 160,
        )),
      ),
    ));
    // 7-second cycle: right strike ~700–1680ms; left ~2800–3570ms.
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(LivingWeatherScene), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 2200));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
