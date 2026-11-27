import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:ready_to_go/src/data/open_meteo_weather_repository.dart';
import 'package:ready_to_go/src/data/weather_preview_scenarios.dart';
import 'package:ready_to_go/src/features/weather/weather_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';
import 'package:ready_to_go/src/widgets/living_illustrations.dart';

import 'weather_models_test.dart' show testNow;
import 'weather_repository_test.dart' show testProfile;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('partly-cloudy compact icons use separate day/night artwork', () async {
    expect(weatherStaticAssetFor(2, isNight: false),
        'weather_partly_day_compact.svg');
    expect(weatherStaticAssetFor(2, isNight: true),
        'weather_partly_night_compact.svg');
    expect(WeatherPreviewScenario.partlyCloudyNight.isNight, isTrue);
    expect(WeatherPreviewScenario.partlyCloudyNight.weatherCode, 2);

    final day = await rootBundle.loadString(
        'assets/illustrations/weather_partly_day_compact.svg');
    final night = await rootBundle.loadString(
        'assets/illustrations/weather_partly_night_compact.svg');
    expect(day, contains('<circle cx="56" cy="46"'));
    // Foreground cloud is opaque and the day rays belong to its sun, not
    // a separate full-size underlying sun image.
    expect(day, contains('fill="#FFFFFF"'));
    expect(day, isNot(contains('weather_sun.svg')));
    expect(night, contains('<!-- Compact nighttime partly-cloudy'));
    expect(night, contains('fill="#FFD15C"'));
    expect(night, isNot(contains('<circle')));
    expect(night, isNot(contains('weather_sun.svg')));
    expect(night, isNot(contains('M56 15 V5')));
  });

  test('small clear/night/storm icon mapping stays compatible', () {
    expect(weatherStaticAssetFor(0, isNight: false), 'weather_sun.svg');
    expect(weatherStaticAssetFor(0, isNight: true), 'weather_moon.svg');
    expect(weatherStaticAssetFor(95, isNight: false), 'weather_cloud.svg');
    expect(weatherStaticAssetFor(95, isNight: true), 'weather_cloud.svg');
  });

  test('storm restores six drops without hiding lanes during either bolt',
      () async {
    final right = await rootBundle.loadString(
        'assets/illustrations/weather_storm.svg');
    final left = await rootBundle.loadString(
        'assets/illustrations/weather_storm_left.svg');
    for (final bolt in [left, right]) {
      expect(bolt, contains('fill="#FFD15C"'));
      expect(bolt, contains('stroke="#2359BC"'));
      expect(bolt, contains('stroke-linejoin="round"'));
      // No nested subpaths or independently drawn blue line inside the bolt.
      expect(RegExp(r'<path\b').allMatches(bolt).length, 1);
      expect(bolt, isNot(contains('<line')));
    }
    // Restore the approved six-lane fan, not the v1.1.1 two-lane workaround.
    expect(weatherStormRainLanes, [55, 67, 74, 80, 96, 108]);
  });

  testWidgets('offline cached Weather shows only a simple last-updated line',
      (tester) async {
    final repository = OpenMeteoWeatherRepository(
      clock: () => testNow,
      client: MockClient((request) async =>
          throw StateError('Preview must not make network requests')),
    );
    final controller = CampusWeatherController(
      profile: testProfile,
      repository: repository,
      previewMode: true,
    );
    await controller.initialize();
    controller.setPreviewScenario(WeatherPreviewScenario.offlineWithCache);
    await tester.pumpWidget(MaterialApp(
      theme: readyTheme(),
      home: Scaffold(body: WeatherScreen(
        profile: testProfile, controller: controller, active: true)),
    ));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Last updated 2 hours ago'), findsOneWidget);
    expect(find.textContaining('Showing last known weather'), findsNothing);
    expect(find.textContaining('weather · Last updated'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    repository.dispose();
  });
}
