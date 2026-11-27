import 'package:flutter/foundation.dart';
import '../domain/campus_weather_models.dart';
import '../domain/setup_selection.dart';

/// Independent typed weather fixtures. Never use a test snapshot for a live
/// request, cache write, official announcement, or authoritative class status.
enum WeatherPreviewGroup {
  day('Daytime conditions'), night('Nighttime conditions'),
  forecast('Forecast and weather logic'), availability('Data availability');
  const WeatherPreviewGroup(this.label);
  final String label;
}

enum WeatherPreviewScenario {
  sunnyDay(WeatherPreviewGroup.day, 'Sunny', 'Clear daytime art and current measurement.', 0),
  partlyCloudyDay(WeatherPreviewGroup.day, 'Partly cloudy', 'Partly cloudy daytime art.', 2),
  cloudyDay(WeatherPreviewGroup.day, 'Overcast', 'Overcast illustration and label.', 3),
  fogDay(WeatherPreviewGroup.day, 'Fog', 'Fog label and supported cloud artwork.', 45),
  lightRainDay(WeatherPreviewGroup.day, 'Light rain', 'Rain art and precipitation probability.', 61),
  heavyRainDay(WeatherPreviewGroup.day, 'Heavy rain', 'Heavy rain art, no class-status change.', 65),
  thunderstormDay(WeatherPreviewGroup.day, 'Thunderstorm', 'Original storm animation, no class-status change.', 95),
  windyDay(WeatherPreviewGroup.day, 'Windy', 'Breezy presentation and wind speed.', 2),
  clearNight(WeatherPreviewGroup.night, 'Clear', 'Night-clear artwork.', 0),
  partlyCloudyNight(WeatherPreviewGroup.night, 'Partly cloudy', 'Nighttime partly cloudy condition.', 2),
  cloudyNight(WeatherPreviewGroup.night, 'Cloudy', 'Nighttime cloud condition.', 3),
  lightRainNight(WeatherPreviewGroup.night, 'Light rain', 'Nighttime rain.', 61),
  heavyRainNight(WeatherPreviewGroup.night, 'Heavy rain', 'Nighttime heavy rain.', 65),
  thunderstormNight(WeatherPreviewGroup.night, 'Thunderstorm', 'Nighttime storm artwork.', 95),
  changingForecast(WeatherPreviewGroup.forecast, 'Changing hourly and daily forecast',
      'Sunny now, rain in later hours and storm on a later day.', 0),
  dayNightTransition(WeatherPreviewGroup.forecast, 'Sunrise and sunset',
      'Illustration follows simulated Manila clock: 06:00–18:00 day (fixture boundaries).', 0),
  differentCampuses(WeatherPreviewGroup.forecast, 'Different campus weather',
      'Main campus clear, Annex rainy, other school stormy. Switch test profile.', 0),
  unknownCode(WeatherPreviewGroup.forecast, 'Unknown condition', 'Unknown code uses existing safe fallback.', 4),
  missingMeasurements(WeatherPreviewGroup.forecast, 'Missing optional measurements',
      'Do not invent wind, feels-like or rain probability.', 2),
  loading(WeatherPreviewGroup.availability, 'Loading until retry', 'Loading indicator, no fake data; refresh recovers.', 2),
  delayed(WeatherPreviewGroup.availability, 'Delayed response', 'Loading, then successful response after two seconds.', 2),
  offlineWithCache(WeatherPreviewGroup.availability, 'Offline with cache',
      'Retain a two-hour-old snapshot and stale label; retry recovers.', 61),
  apiUnavailable(WeatherPreviewGroup.availability, 'Unavailable without cache',
      'No fabricated temperature; refresh recovers.', 2),
  partialNoHourly(WeatherPreviewGroup.availability, 'Missing hourly forecast',
      'Current and daily remain visible.', 2),
  partialNoCurrent(WeatherPreviewGroup.availability, 'Missing current weather',
      'Forecast stays available; retry recovers.', 61),
  partialNoDaily(WeatherPreviewGroup.availability, 'Missing daily forecast',
      'Current and hourly remain visible.', 2),
  invalidCoordinates(WeatherPreviewGroup.availability, 'Unavailable coordinates',
      'No network request; use existing unavailable-location UI.', 2),
  invalidPayload(WeatherPreviewGroup.availability, 'Invalid response',
      'Simulated rejected payload; no current values; retry recovers.', 2);
  const WeatherPreviewScenario(this.group, this.label, this.expected, this.weatherCode);
  final WeatherPreviewGroup group;
  final String label, expected;
  final int weatherCode;
  bool get isNight => group == WeatherPreviewGroup.night;
  bool get hasSampleData => this != WeatherPreviewScenario.loading && this != WeatherPreviewScenario.delayed &&
    this != WeatherPreviewScenario.apiUnavailable && this != WeatherPreviewScenario.invalidCoordinates &&
    this != WeatherPreviewScenario.invalidPayload;
}

const _sampleOnlyLocation = CampusCoordinates(0, 0);

CampusWeatherSnapshot? buildSimulatedWeather({required WeatherPreviewScenario scene,
    required StudentProfile profile, required DateTime now, bool recovered = false,
    Map<String, int>? campusCodes}) {
  if (!kDebugMode || (!scene.hasSampleData && !recovered)) return null;
  final local = manilaWallTime(now);
  final historical = scene == WeatherPreviewScenario.offlineWithCache && !recovered;
  final fetchedAt = historical ? now.subtract(const Duration(hours: 2)) : now;
  final sampleLocal = manilaWallTime(fetchedAt);
  final localHourUtc = DateTime.utc(sampleLocal.year, sampleLocal.month,
      sampleLocal.day, sampleLocal.hour)
    .subtract(manilaOffset);
  final localToday = DateTime.utc(local.year, local.month, local.day);
  final isNight = scene == WeatherPreviewScenario.dayNightTransition
    ? local.hour < 6 || local.hour >= 18 : scene.isNight;
  final code = scene == WeatherPreviewScenario.differentCampuses
    ? (campusCodes?['${profile.schoolId}/${profile.campusId}'] ?? scene.weatherCode)
    : scene.weatherCode;
  final veryRainy = code == 65 || code == 95;
  final wet = veryRainy || code == 61;
  final sampleTemp = isNight ? 25.0 : veryRainy ? 26.0 : code == 45 ? 27.0 : 30.0;
  final rainChance = veryRainy ? 95.0 : wet ? 75.0 : 15.0;
  final wind = code == 95 ? 29.0 : scene == WeatherPreviewScenario.windyDay ? 22.0 : 8.0;
  final missing = scene == WeatherPreviewScenario.missingMeasurements;
  final current = scene == WeatherPreviewScenario.partialNoCurrent && !recovered ? null :
    CurrentCampusWeather(validAt: localHourUtc, temperature: sampleTemp,
      code: code, isDay: !isNight, feelsLike: missing ? null : sampleTemp + 2,
      windSpeed: missing ? null : wind);
  final hours = scene == WeatherPreviewScenario.partialNoHourly && !recovered
    ? <HourlyCampusWeather>[] : List<HourlyCampusWeather>.generate(24, (index) {
      final hourlyCode = index >= 6 && index <= 9 && !wet ? 61 : code;
      return HourlyCampusWeather(time: localHourUtc.add(Duration(hours: index)),
        temperature: sampleTemp + (index.isEven ? 0 : 1),
        rainChance: missing ? null : hourlyCode == 61 && !wet ? 70.0 : rainChance,
        windSpeed: missing ? null : wind, code: hourlyCode);
    }, growable: false);
  final days = scene == WeatherPreviewScenario.partialNoDaily && !recovered ? <DailyCampusWeather>[] :
    List<DailyCampusWeather>.generate(3, (index) => DailyCampusWeather(
      day: localToday.add(Duration(days: index)), high: sampleTemp + 2 - index,
      low: sampleTemp - 3, code: scene == WeatherPreviewScenario.changingForecast
        ? [0, 61, 95][index] : code), growable: false);
  return CampusWeatherSnapshot(schoolId: profile.schoolId, campusId: profile.campusId,
    coordinates: _sampleOnlyLocation, fetchedAt: fetchedAt, current: current,
    hourly: hours, daily: days);
}
