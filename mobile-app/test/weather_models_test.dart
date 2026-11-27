import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/campus_weather_models.dart';
import 'package:ready_to_go/src/domain/home_models.dart';

final testNow = DateTime.utc(2026, 11, 22, 4, 30); // 12:30 in Manila
const testLocation = CampusCoordinates(10.35583, 123.90894);

Map<String, dynamic> fullWeatherJson({int currentCode = 2, int futureCode = 61}) {
  final local = DateTime.utc(2026, 11, 22, 12); // Local calendar formatting only
  String timestamp(DateTime time) => '${time.year.toString().padLeft(4, '0')}-'
    '${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}T'
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  String date(DateTime time) => timestamp(time).substring(0, 10);
  return {
    'timezone': 'Asia/Manila', 'utc_offset_seconds': 28800,
    'current': {'time': '2026-11-22T12:30', 'temperature_2m': 28.2,
      'apparent_temperature': 30.5, 'is_day': 1, 'weather_code': currentCode,
      'wind_speed_10m': 8.5},
    'hourly': {
      'time': List.generate(24, (i) => timestamp(local.add(Duration(hours: i)))),
      'temperature_2m': List.generate(24, (i) => i == 1 ? 27.0 : 28.0),
      'precipitation_probability': List.generate(24, (i) => i == 1 ? 75 : 20),
      'weather_code': List.generate(24, (i) => i == 1 ? futureCode : currentCode),
      'wind_speed_10m': List.generate(24, (i) => i == 1 ? 14 : 8),
    },
    'daily': {
      'time': List.generate(3, (i) => date(local.add(Duration(days: i)))),
      'temperature_2m_max': [30.0, 29.0, 31.0],
      'temperature_2m_min': [25.0, 24.0, 24.0],
      'weather_code': [2, 61, 3],
    },
  };
}

CampusWeatherSnapshot testSnapshot({int currentCode = 2}) => parseOpenMeteo(
  fullWeatherJson(currentCode: currentCode),
  schoolId: 'preview-usc', campusId: 'preview-usc-talamban',
  coordinates: testLocation, fetchedAt: testNow);

void main() {
  test('Manila hourly timestamps and midnight rollover do not use device timezone', () {
    expect(parseManilaLocal('2026-11-22T00:00'), DateTime.utc(2026, 11, 21, 16));
    expect(manilaDayKey(DateTime.utc(2026, 11, 21, 16)), '2026-11-22');
    final snapshot = testSnapshot();
    final hours = snapshot.upcomingHours(testNow);
    expect(hours.length, 24);
    expect(hours.first.time, DateTime.utc(2026, 11, 22, 4));
    expect(manilaDayKey(hours.last.time), '2026-11-23');
    expect(snapshot.upcomingDays(testNow).length, 3);
  });

  test('WMO condition must never change rainy night to a clear-moon scene', () {
    expect(weatherArt(61, isDay: false), WeatherCondition.rainy);
    expect(weatherArt(95, isDay: false), WeatherCondition.storm);
    expect(weatherArt(0, isDay: false), WeatherCondition.nightClear);
    expect(weatherDescription(95), 'Thunderstorm');
    expect(weatherDescription(900), 'Conditions unavailable');
    expect(weatherArt(900, isDay: true), WeatherCondition.unknown);
  });

  test('partial response retains valid hourly/daily sections without invented current', () {
    final raw = fullWeatherJson();
    raw['current'] = {'temperature_2m': 'broken'};
    final result = parseOpenMeteo(raw, schoolId: 's', campusId: 'c',
      coordinates: testLocation, fetchedAt: testNow);
    expect(result.current, isNull);
    expect(result.hourly.length, 24);
    expect(result.daily.length, 3);
  });

  test('null and unreasonable data are omitted, not converted to zero', () {
    final raw = fullWeatherJson();
    (raw['hourly'] as Map)['temperature_2m'] = [999, null];
    (raw['hourly'] as Map)['precipitation_probability'] = [120, -2];
    final result = parseOpenMeteo(raw, schoolId: 's', campusId: 'c',
      coordinates: testLocation, fetchedAt: testNow);
    expect(result.hourly[0].temperature, isNull);
    expect(result.hourly[0].rainChance, isNull);
    expect(result.hourly[1].temperature, isNull);
    expect(result.hourly[1].rainChance, isNull);
  });

  test('invalid timezone or entirely empty response is rejected', () {
    final raw = fullWeatherJson();
    raw['timezone'] = 'UTC';
    expect(() => parseOpenMeteo(raw, schoolId: 's', campusId: 'c',
      coordinates: testLocation, fetchedAt: testNow), throwsFormatException);
    final empty = {'timezone':'Asia/Manila', 'utc_offset_seconds':28800};
    expect(() => parseOpenMeteo(empty, schoolId: 's', campusId: 'c',
      coordinates: testLocation, fetchedAt: testNow), throwsFormatException);
  });

  test('persisted data key and freshness tie to campus/time', () {
    final snapshot = testSnapshot();
    final restored = CampusWeatherSnapshot.fromSaved(snapshot.toJson());
    expect(restored.matches('preview-usc', 'preview-usc-talamban', testLocation), true);
    expect(restored.matches('preview-usc', 'other-campus', testLocation), false);
    expect(restored.isFresh(testNow.add(const Duration(minutes: 19))), true);
    expect(restored.isFresh(testNow.add(const Duration(minutes: 20))), false);
    expect(restored.current?.temperature, 28.2);
  });

  test('old forecasts never appear as future hours', () {
    final snap = testSnapshot();
    expect(snap.upcomingHours(testNow.add(const Duration(days: 2))), isEmpty);
  });
}
