import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:ready_to_go/src/data/open_meteo_weather_repository.dart';
import 'package:ready_to_go/src/data/weather_preview_scenarios.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/features/weather/weather_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

import 'weather_models_test.dart' show testNow;
import 'weather_repository_test.dart' show testProfile;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('preview scenes use only simulated data and never call Open-Meteo', () async {
    var requests = 0;
    final repository = OpenMeteoWeatherRepository(
      clock: () => testNow,
      client: MockClient((request) async {
        requests++;
        throw StateError('Preview must not contact any server');
      }),
    );
    var resolverCalls = 0;
    final controller = CampusWeatherController(
      profile: testProfile,
      repository: repository,
      previewMode: true,
      coordinateResolver: (_) async {
        resolverCalls++;
        throw StateError('Preview must not resolve coordinates');
      },
    );
    await controller.initialize();
    expect(controller.isPreviewMode, isTrue);
    expect(controller.snapshot?.current?.description, 'Clear sky');
    expect(controller.snapshot?.upcomingHours(testNow).length, 24);
    expect(controller.snapshot?.upcomingDays(testNow).length, 3);

    controller.setPreviewScenario(WeatherPreviewScenario.heavyRainDay);
    expect(controller.snapshot?.current?.art, WeatherCondition.heavyRain);
    expect(controller.snapshot?.current?.isDay, isTrue);

    controller.setPreviewScenario(WeatherPreviewScenario.heavyRainNight);
    expect(controller.snapshot?.current?.art, WeatherCondition.heavyRain);
    expect(controller.snapshot?.current?.isDay, isFalse);

    controller.setPreviewScenario(WeatherPreviewScenario.clearNight);
    expect(controller.snapshot?.current?.art, WeatherCondition.nightClear);

    controller.setPreviewScenario(WeatherPreviewScenario.offlineWithCache);
    expect(controller.stale, isTrue);
    expect(controller.failed, isTrue);
    expect(controller.snapshot, isNotNull);

    controller.setPreviewScenario(WeatherPreviewScenario.partialNoHourly);
    expect(controller.snapshot?.current, isNotNull);
    expect(controller.snapshot?.hourly, isEmpty);
    expect(controller.snapshot?.daily.length, 3);

    controller.setPreviewScenario(WeatherPreviewScenario.partialNoCurrent);
    expect(controller.snapshot?.current, isNull);
    expect(controller.snapshot?.hourly.length, 24);

    controller.setPreviewScenario(WeatherPreviewScenario.apiUnavailable);
    expect(controller.snapshot, isNull);
    expect(controller.failed, isTrue);

    // Retry recovers locally using an explicitly simulated scene.
    controller.setPreviewScenario(WeatherPreviewScenario.apiUnavailable);
    expect(await controller.refresh(manual: true), isTrue);
    expect(controller.previewScenario, WeatherPreviewScenario.apiUnavailable);
    expect(controller.previewRecovered, isTrue);
    expect(requests, 0);

    controller.setPreviewScenario(WeatherPreviewScenario.loading);
    expect(controller.snapshot, isNull);
    expect(controller.busy, isTrue);
    expect(controller.resolving, isTrue);

    await controller.ensureFresh();
    await controller.refresh(manual: true);
    expect(requests, 0);
    expect(resolverCalls, 0);
    controller.dispose();
    repository.dispose();
  });

  testWidgets('weather preview conditions work without developer labels on student screen',
      (tester) async {
    final repo = OpenMeteoWeatherRepository(clock: () => testNow,
      client: MockClient((request) async => throw StateError('No network')));
    final controller = CampusWeatherController(profile: testProfile,
      repository: repo, previewMode: true);
    await controller.initialize();
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: Scaffold(body: WeatherScreen(
        profile: testProfile, controller: controller, active: true))));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('SIMULATED WEATHER · PREVIEW ONLY'), findsNothing);
    expect(find.text(WeatherPreviewScenario.sunnyDay.label), findsNothing);
    expect(find.text('Next hours'), findsOneWidget);
    expect(find.text('Coming days'), findsOneWidget);
    expect(find.text('Hourly forecast'), findsNothing);
    expect(find.textContaining('Weather data:'), findsNothing);
    expect(find.textContaining('Model-based forecast'), findsNothing);

    controller.setPreviewScenario(WeatherPreviewScenario.apiUnavailable);
    await tester.pump();
    expect(find.text('Weather is taking a little break'), findsOneWidget);
    expect(find.text('30°C'), findsNothing);

    controller.setPreviewScenario(WeatherPreviewScenario.lightRainNight);
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.text('Rain'), findsWidgets);
    expect(find.text('SIMULATED WEATHER · PREVIEW ONLY'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    repo.dispose();
  });

  testWidgets('moon illustration has no decorative star strokes', (tester) async {
    // Deliberately inspect the bundled original SVG asset in the test runtime.
    final asset = await rootBundle.loadString('assets/illustrations/weather_moon.svg');
    expect(asset, contains('M96 17'));
    expect(asset, isNot(contains('M35 23V35')));
    expect(asset, isNot(contains('M125 22V32')));
  });
}
