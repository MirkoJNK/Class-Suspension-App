import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/open_meteo_weather_repository.dart';
import 'package:ready_to_go/src/domain/campus_weather_models.dart';
import 'package:ready_to_go/src/features/weather/weather_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

import 'weather_models_test.dart' show testNow, testLocation, testSnapshot;
import 'weather_repository_test.dart' show testProfile;

class MemoryWeatherRepository extends OpenMeteoWeatherRepository {
  MemoryWeatherRepository({required this.weather, this.offline = false,
    DateTime Function()? clock})
    : super(clock: clock ?? (() => testNow));
  CampusWeatherSnapshot? weather;
  CampusWeatherSnapshot? saved;
  bool offline;
  int requests = 0;
  @override
  Future<CampusWeatherSnapshot> fetch(profile, CampusCoordinates coordinates) async {
    requests++;
    if (offline || weather == null) throw const WeatherUnavailable('offline');
    return weather!;
  }
  @override
  Future<CampusWeatherSnapshot?> readCache(profile, CampusCoordinates coordinates) async => saved;
  @override
  Future<void> writeCache(profile, CampusWeatherSnapshot snapshot) async {
    saved = snapshot;
  }
}

CampusWeatherController makeController(MemoryWeatherRepository repo, {
  bool hasLocation = true,
}) => CampusWeatherController(profile: testProfile, repository: repo,
  coordinateResolver: (profile) async => hasLocation ? testLocation : null);

Future<void> showScreen(WidgetTester tester, CampusWeatherController controller) async {
  await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: Scaffold(
    body: WeatherScreen(profile: testProfile, controller: controller, active: true))));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 70));
}

void main() {
  test('smart cache uses one request and deduplicates repeated eligible opens', () async {
    final repo = MemoryWeatherRepository(weather: testSnapshot());
    final controller = makeController(repo);
    await controller.initialize();
    await controller.ensureFresh();
    await controller.ensureFresh();
    expect(repo.requests, 1);
    expect(controller.snapshot?.current?.temperature, 28.2);
    expect(controller.fresh, true);
    controller.dispose(); repo.dispose();
  });

  test('failed refresh keeps last-known data and exposes honest failed state', () async {
    var simulatedNow = testNow;
    final repo = MemoryWeatherRepository(weather: testSnapshot(),
      clock: () => simulatedNow);
    final controller = makeController(repo);
    await controller.initialize();
    simulatedNow = simulatedNow.add(const Duration(seconds: 4));
    repo.offline = true;
    final ok = await controller.refresh(manual: true);
    expect(ok, false);
    expect(controller.failed, true);
    expect(controller.snapshot?.current?.temperature, 28.2);
    controller.dispose(); repo.dispose();
  });

  test('missing campus coordinate never calls the weather API', () async {
    final repo = MemoryWeatherRepository(weather: testSnapshot());
    final controller = makeController(repo, hasLocation: false);
    await controller.initialize();
    expect(controller.noCoordinates, true);
    expect(repo.requests, 0);
    controller.dispose(); repo.dispose();
  });

  testWidgets('current hero stays current when user selects future rainy hour', (tester) async {
    final repo = MemoryWeatherRepository(weather: testSnapshot());
    final controller = makeController(repo);
    await controller.initialize();
    await showScreen(tester, controller);
    expect(find.text('Weather'), findsOneWidget);
    expect(find.text('Next hours'), findsOneWidget);
    expect(find.text('Coming days'), findsOneWidget);
    expect(find.text('Feels like 31°C'), findsOneWidget);
    await tester.tap(find.text('1 PM'));
    await tester.pump(const Duration(milliseconds: 270));
    expect(find.text('Rain'), findsWidgets);
    expect(find.text('Feels like 31°C'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose(); repo.dispose();
  });

  testWidgets('unknown-campus state stays branded without invented temperature', (tester) async {
    final repo = MemoryWeatherRepository(weather: testSnapshot());
    final controller = makeController(repo, hasLocation: false);
    await controller.initialize();
    await showScreen(tester, controller);
    expect(find.text("Weather isn't available for this campus yet"), findsOneWidget);
    expect(find.text('28°C'), findsNothing);
    expect(find.textContaining('Talamban Campus'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose(); repo.dispose();
  });

  testWidgets('offline with no cache keeps a useful Retry instead of fake data', (tester) async {
    final repo = MemoryWeatherRepository(weather: null, offline: true);
    final controller = makeController(repo);
    await controller.initialize();
    await showScreen(tester, controller);
    expect(find.text('Weather is taking a little break'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('28°C'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose(); repo.dispose();
  });
}
