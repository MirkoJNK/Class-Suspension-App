import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ready_to_go/src/data/open_meteo_weather_repository.dart';
import 'package:ready_to_go/src/data/campus_weather_coordinates.dart';
import 'package:ready_to_go/src/domain/campus_weather_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'weather_models_test.dart' show fullWeatherJson, testNow, testLocation;

const testProfile = StudentProfile(schoolId: 'preview-usc', schoolName: 'USC',
  campusId: 'preview-usc-talamban', campusName: 'Talamban Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

void main() {
  test('strict Open-Meteo free endpoint with grouped request and no key/GPS', () async {
    Uri? requested;
    final repo = OpenMeteoWeatherRepository(client: MockClient((request) async {
      requested = request.url;
      return http.Response(jsonEncode(fullWeatherJson()), 200);
    }), clock: () => testNow);
    final snapshot = await repo.fetch(testProfile, testLocation);
    expect(snapshot.current?.temperature, 28.2);
    expect(requested?.scheme, 'https');
    expect(requested?.host, 'api.open-meteo.com');
    expect(requested?.path, '/v1/forecast');
    expect(requested!.queryParameters.containsKey('apikey'), false);
    expect(requested!.queryParameters.containsKey('current'), true);
    expect(requested!.queryParameters.containsKey('hourly'), true);
    expect(requested!.queryParameters.containsKey('daily'), true);
    expect(requested!.queryParameters['timezone'], 'Asia/Manila');
    expect(requested!.queryParameters['forecast_hours'], '24');
    expect(requested!.queryParameters['forecast_days'], '3');
    repo.dispose();
  });

  test('HTTP errors and malformed payloads never create fake weather', () async {
    for (final status in <int>[429, 500]) {
      final repo = OpenMeteoWeatherRepository(client: MockClient((request) async =>
        http.Response('Unavailable', status)), clock: () => testNow);
      await expectLater(repo.fetch(testProfile, testLocation), throwsA(isA<WeatherUnavailable>()));
      repo.dispose();
    }
    final repo = OpenMeteoWeatherRepository(client: MockClient((request) async =>
      http.Response('{not valid JSON', 200)), clock: () => testNow);
    await expectLater(repo.fetch(testProfile, testLocation), throwsA(isA<WeatherUnavailable>()));
    repo.dispose();
  });

  test('coordinate resolver uses explicit verified IDs, not the same city', () async {
    final result = await resolveCampusCoordinates(testProfile);
    expect(result?.latitude, 10.35583);
    expect(result?.longitude, 123.90894);
    const other = StudentProfile(schoolId: 'preview-usc', schoolName: 'USC',
      campusId: 'preview-usc-downtown', campusName: 'Downtown Campus', city: 'Cebu City',
      educationLevel: 'college', notificationsRequested: false,
      notificationPermission: NotificationPermissionState.notRequested);
    expect(await resolveCampusCoordinates(other), isNull);
  });

  test('legacy saved profile remains valid without coordinates', () {
    final raw = testProfile.toJson();
    raw.remove('latitude'); raw.remove('longitude');
    final old = StudentProfile.fromJson(raw);
    expect(old.latitude, isNull);
    expect(old.longitude, isNull);
    final withCoords = StudentProfile.fromJson({...raw, 'latitude': 10.35,
      'longitude': 123.91});
    expect(withCoords.latitude, closeTo(10.35, .0001));
  });
}
