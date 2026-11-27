import 'dart:math' as math;

import 'home_models.dart';

/// Forecasts use Asia/Manila (UTC+08) regardless of the device timezone.
const Duration manilaOffset = Duration(hours: 8);

DateTime manilaWallTime(DateTime instant) => instant.toUtc().add(manilaOffset);

DateTime parseManilaLocal(String value) {
  // Open-Meteo's local ISO8601 values normally have no UTC offset.
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?$').hasMatch(value)) {
    throw const FormatException('Invalid Asia/Manila timestamp');
  }
  return DateTime.parse('${value.length == 16 ? '$value:00' : value}+08:00').toUtc();
}

String manilaDayKey(DateTime instant) {
  final day = manilaWallTime(instant);
  return '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

class CampusCoordinates {
  const CampusCoordinates(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
  bool get valid => latitude.isFinite && longitude.isFinite &&
      latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180;
}

bool _validTemp(num? value) => value != null && value.isFinite && value >= -100 && value <= 65;
bool _validWind(num? value) => value != null && value.isFinite && value >= 0 && value <= 450;
bool _validChance(num? value) => value != null && value.isFinite && value >= 0 && value <= 100;

double? _value(dynamic raw, bool Function(num?) check) => raw is num && check(raw) ? raw.toDouble() : null;
int? _code(dynamic raw) => raw is int && raw >= 0 && raw <= 99 ? raw : null;

String weatherDescription(int? code, {bool isDay = true}) {
  return switch (code) {
    0 => isDay ? 'Clear sky' : 'Clear night',
    1 => 'Mainly clear', 2 => 'Partly cloudy', 3 => 'Overcast',
    45 || 48 => 'Foggy', 51 || 53 || 55 || 56 || 57 => 'Drizzle',
    61 || 63 || 66 => 'Rain', 65 || 67 => 'Heavy rain',
    71 || 73 || 75 || 77 => 'Snow',
    80 || 81 => 'Rain showers', 82 => 'Heavy showers',
    85 || 86 => 'Snow showers',
    95 => 'Thunderstorm', 96 || 99 => 'Thunderstorm with hail',
    _ => 'Conditions unavailable',
  };
}

WeatherCondition weatherArt(int? code, {required bool isDay}) {
  return switch (code) {
    0 || 1 => isDay ? WeatherCondition.sunny : WeatherCondition.nightClear,
    2 => WeatherCondition.partlyCloudy,
    3 || 45 || 48 || 71 || 73 || 75 || 77 || 85 || 86 => WeatherCondition.cloudy,
    51 || 53 || 55 || 56 || 57 || 61 || 63 || 66 || 80 || 81 => WeatherCondition.rainy,
    65 || 67 || 82 => WeatherCondition.heavyRain,
    95 || 96 || 99 => WeatherCondition.storm,
    _ => WeatherCondition.unknown,
  };
}

bool isWetWeather(int? code) => switch (code) {
  51 || 53 || 55 || 56 || 57 || 61 || 63 || 65 || 66 || 67 ||
  71 || 73 || 75 || 77 || 80 || 81 || 82 || 85 || 86 || 95 || 96 || 99 => true,
  _ => false,
};

class CurrentCampusWeather {
  const CurrentCampusWeather({required this.validAt, required this.temperature,
    required this.code, required this.isDay, this.feelsLike, this.windSpeed});
  final DateTime validAt;
  final double temperature;
  final int? code;
  final bool isDay;
  final double? feelsLike, windSpeed;
  String get description => weatherDescription(code, isDay: isDay);
  WeatherCondition get art => weatherArt(code, isDay: isDay);
  Map<String, dynamic> toJson() => {'time': validAt.toIso8601String(), 'temperature': temperature,
    'code': code, 'isDay': isDay, 'feelsLike': feelsLike, 'windSpeed': windSpeed};
  factory CurrentCampusWeather.fromSaved(Map<String, dynamic> j) {
    final temp = _value(j['temperature'], _validTemp);
    if (temp == null || j['isDay'] is! bool) {
      throw const FormatException('Invalid cached current temperature');
    }
    return CurrentCampusWeather(
      validAt: DateTime.parse(j['time'] as String).toUtc(),
      temperature: temp, code: _code(j['code']), isDay: j['isDay'] as bool,
      feelsLike: _value(j['feelsLike'], _validTemp),
      windSpeed: _value(j['windSpeed'], _validWind));
  }
}

class HourlyCampusWeather {
  const HourlyCampusWeather({required this.time, this.temperature, this.rainChance,
    this.windSpeed, this.code});
  final DateTime time;
  final double? temperature, rainChance, windSpeed;
  final int? code;
  bool get hasData => temperature != null || rainChance != null || windSpeed != null || code != null;
  String get description => weatherDescription(code);
  Map<String, dynamic> toJson() => {'time': time.toIso8601String(), 'temperature': temperature,
    'rainChance': rainChance, 'windSpeed': windSpeed, 'code': code};
  factory HourlyCampusWeather.fromSaved(Map<String, dynamic> j) => HourlyCampusWeather(
    time: DateTime.parse(j['time'] as String).toUtc(),
    temperature: _value(j['temperature'], _validTemp),
    rainChance: _value(j['rainChance'], _validChance),
    windSpeed: _value(j['windSpeed'], _validWind), code: _code(j['code']));
}

class DailyCampusWeather {
  const DailyCampusWeather({required this.day, this.high, this.low, this.code});
  final DateTime day; // UTC midnight *of the Manila calendar day*, not an instant in Manila.
  final double? high, low;
  final int? code;
  bool get hasData => high != null || low != null || code != null;
  String get description => weatherDescription(code);
  String get dayKey => '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
  Map<String, dynamic> toJson() => {'day': day.toIso8601String(), 'high': high,
      'low': low, 'code': code};
  factory DailyCampusWeather.fromSaved(Map<String, dynamic> j) => DailyCampusWeather(
    day: DateTime.parse(j['day'] as String).toUtc(),
    high: _value(j['high'], _validTemp), low: _value(j['low'], _validTemp),
    code: _code(j['code']));
}

class CampusWeatherSnapshot {
  const CampusWeatherSnapshot({required this.schoolId, required this.campusId,
    required this.coordinates, required this.fetchedAt,
    this.current, this.hourly = const [], this.daily = const []});
  final String schoolId, campusId;
  final CampusCoordinates coordinates;
  final DateTime fetchedAt;
  final CurrentCampusWeather? current;
  final List<HourlyCampusWeather> hourly;
  final List<DailyCampusWeather> daily;
  bool get hasAny => current != null || hourly.isNotEmpty || daily.isNotEmpty;
  bool isFresh(DateTime at) => !fetchedAt.isAfter(at.add(const Duration(minutes: 5))) &&
    at.difference(fetchedAt) < const Duration(minutes: 20);
  bool matches(String school, String campus, CampusCoordinates location) =>
    schoolId == school && campusId == campus &&
    (coordinates.latitude - location.latitude).abs() < 0.00001 &&
    (coordinates.longitude - location.longitude).abs() < 0.00001;
  List<HourlyCampusWeather> upcomingHours(DateTime now) {
    final local = manilaWallTime(now);
    final hourStart = DateTime.utc(local.year, local.month, local.day, local.hour)
      .subtract(manilaOffset);
    return hourly.where((v) => !v.time.isBefore(hourStart) && v.hasData)
      .take(24).toList(growable: false);
  }
  List<DailyCampusWeather> upcomingDays(DateTime now) {
    final today = manilaDayKey(now);
    return daily.where((v) => v.dayKey.compareTo(today) >= 0 && v.hasData)
      .take(3).toList(growable: false);
  }
  Map<String, dynamic> toJson() => {
    'version': 1, 'schoolId': schoolId, 'campusId': campusId,
    'latitude': coordinates.latitude, 'longitude': coordinates.longitude,
    'fetchedAt': fetchedAt.toIso8601String(), 'current': current?.toJson(),
    'hourly': hourly.map((v) => v.toJson()).toList(),
    'daily': daily.map((v) => v.toJson()).toList(),
  };
  factory CampusWeatherSnapshot.fromSaved(Map<String, dynamic> j) {
    if (j['version'] != 1) throw const FormatException('Weather cache version');
    final location = CampusCoordinates((j['latitude'] as num).toDouble(),
        (j['longitude'] as num).toDouble());
    if (!location.valid) throw const FormatException('Invalid cached coordinates');
    final snapshot = CampusWeatherSnapshot(
      schoolId: j['schoolId'] as String, campusId: j['campusId'] as String,
      coordinates: location, fetchedAt: DateTime.parse(j['fetchedAt'] as String).toUtc(),
      current: j['current'] is Map ? CurrentCampusWeather.fromSaved(Map<String,
          dynamic>.from(j['current'] as Map)) : null,
      hourly: (j['hourly'] as List).map((e) => HourlyCampusWeather.fromSaved(
        Map<String, dynamic>.from(e as Map))).where((v) => v.hasData).toList(),
      daily: (j['daily'] as List).map((e) => DailyCampusWeather.fromSaved(
        Map<String, dynamic>.from(e as Map))).where((v) => v.hasData).toList(),
    );
    if (!snapshot.hasAny) {
      throw const FormatException('Invalid cached forecast');
    }
    return snapshot;
  }
}

/// Convert an API section independently: missing or malformed fields do not
/// invent zeros or poison otherwise valid forecast sections.
CampusWeatherSnapshot parseOpenMeteo(Map<String, dynamic> json, {
  required String schoolId, required String campusId,
  required CampusCoordinates coordinates, required DateTime fetchedAt,
}) {
  if (json['timezone'] != 'Asia/Manila' || json['utc_offset_seconds'] != 28800) {
    throw const FormatException('Unexpected weather timezone');
  }
  CurrentCampusWeather? current;
  try {
    final c = Map<String, dynamic>.from(json['current'] as Map);
    final temp = _value(c['temperature_2m'], _validTemp);
    final day = c['is_day'];
    if (temp != null && (day == 0 || day == 1) && c['time'] is String) {
      final validAt = parseManilaLocal(c['time'] as String);
      if (fetchedAt.toUtc().difference(validAt).abs() <= const Duration(hours: 3)) {
        current = CurrentCampusWeather(
          validAt: validAt, temperature: temp,
          code: _code(c['weather_code']), isDay: day == 1,
          feelsLike: _value(c['apparent_temperature'], _validTemp),
          windSpeed: _value(c['wind_speed_10m'], _validWind));
      }
    }
  } catch (_) { /* Partial provider response: current section unavailable. */ }

  final hourly = <HourlyCampusWeather>[];
  try {
    final h = Map<String, dynamic>.from(json['hourly'] as Map);
    final times = h['time'] as List;
    final temperatures = h['temperature_2m'] as List?;
    final rain = h['precipitation_probability'] as List?;
    final codes = h['weather_code'] as List?;
    final wind = h['wind_speed_10m'] as List?;
    final seen = <DateTime>{};
    for (var i = 0; i < math.min(times.length, 168); i++) {
      try {
        final time = parseManilaLocal(times[i] as String);
        if (!seen.add(time)) continue;
        dynamic indexed(List? values) => values != null && i < values.length ? values[i] : null;
        final point = HourlyCampusWeather(time: time,
          temperature: _value(indexed(temperatures), _validTemp),
          rainChance: _value(indexed(rain), _validChance),
          code: _code(indexed(codes)), windSpeed: _value(indexed(wind), _validWind));
        if (point.hasData) hourly.add(point);
      } catch (_) { /* Invalid row does not become a fake forecast. */ }
    }
    hourly.sort((a, b) => a.time.compareTo(b.time));
  } catch (_) { /* Hourly section unavailable. */ }

  final daily = <DailyCampusWeather>[];
  try {
    final d = Map<String, dynamic>.from(json['daily'] as Map);
    final times = d['time'] as List;
    final highs = d['temperature_2m_max'] as List?;
    final lows = d['temperature_2m_min'] as List?;
    final codes = d['weather_code'] as List?;
    final seen = <String>{};
    for (var i = 0; i < math.min(times.length, 7); i++) {
      try {
        final dayString = times[i] as String;
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dayString) || !seen.add(dayString)) continue;
        final day = DateTime.parse('${dayString}T00:00:00Z').toUtc();
        dynamic indexed(List? values) => values != null && i < values.length ? values[i] : null;
        final point = DailyCampusWeather(day: day, high: _value(indexed(highs), _validTemp),
          low: _value(indexed(lows), _validTemp), code: _code(indexed(codes)));
        if (point.hasData) daily.add(point);
      } catch (_) { /* Invalid day is excluded. */ }
    }
    daily.sort((a, b) => a.day.compareTo(b.day));
  } catch (_) { /* Daily section unavailable. */ }

  final snapshot = CampusWeatherSnapshot(schoolId: schoolId, campusId: campusId,
    coordinates: coordinates, fetchedAt: fetchedAt.toUtc(), current: current,
    hourly: List.unmodifiable(hourly), daily: List.unmodifiable(daily));
  if (!snapshot.hasAny) throw const FormatException('No valid weather data');
  return snapshot;
}
