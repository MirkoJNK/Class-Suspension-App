import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/campus_weather_models.dart';
import '../domain/setup_selection.dart';
import 'campus_weather_coordinates.dart';
import 'weather_preview_scenarios.dart';
import 'school_directory.dart';

class WeatherUnavailable implements Exception {
  const WeatherUnavailable(this.reason);
  final String reason;
  @override
  String toString() => 'WeatherUnavailable($reason)';
}

/// Strictly free, non-commercial endpoint: no API key, subscription, GPS or
/// premium fallback. One combined request per campus refresh.
class OpenMeteoWeatherRepository {
  OpenMeteoWeatherRepository({http.Client? client, SharedPreferencesAsync? prefs,
    DateTime Function()? clock})
    : _client = client ?? http.Client(), _ownsClient = client == null,
      _prefs = prefs ?? SharedPreferencesAsync(), now = clock ?? DateTime.now;
  final http.Client _client;
  final bool _ownsClient;
  final SharedPreferencesAsync _prefs;
  final DateTime Function() now;

  Uri requestUri(CampusCoordinates coord) {
    if (!coord.valid) throw const WeatherUnavailable('campus coordinates');
    return Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': coord.latitude.toStringAsFixed(6),
      'longitude': coord.longitude.toStringAsFixed(6),
      'current': 'temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m',
      'hourly': 'temperature_2m,precipitation_probability,weather_code,wind_speed_10m',
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min',
      'timezone': 'Asia/Manila',
      'forecast_days': '3',
      'forecast_hours': '24',
      'temperature_unit': 'celsius',
      'wind_speed_unit': 'kmh',
      'precipitation_unit': 'mm',
    });
  }

  Future<CampusWeatherSnapshot> fetch(StudentProfile profile, CampusCoordinates coordinates) async {
    if (!coordinates.valid) throw const WeatherUnavailable('campus coordinates');
    try {
      final response = await _client.get(requestUri(coordinates))
        .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw WeatherUnavailable('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) throw const FormatException('Weather payload');
      return parseOpenMeteo(Map<String, dynamic>.from(decoded),
        schoolId: profile.schoolId, campusId: profile.campusId,
        coordinates: coordinates, fetchedAt: now());
    } on WeatherUnavailable {
      rethrow;
    } catch (_) {
      throw const WeatherUnavailable('network or malformed response');
    }
  }

  String _key(StudentProfile profile, CampusCoordinates coord) =>
    'ready_to_go.weather.v1.${Uri.encodeComponent(profile.schoolId)}.'
    '${Uri.encodeComponent(profile.campusId)}.${coord.latitude.toStringAsFixed(6)}.'
    '${coord.longitude.toStringAsFixed(6)}';

  Future<CampusWeatherSnapshot?> readCache(StudentProfile profile, CampusCoordinates coord) async {
    try {
      final raw = await _prefs.getString(_key(profile, coord));
      if (raw == null) return null;
      final result = CampusWeatherSnapshot.fromSaved(
        Map<String, dynamic>.from(jsonDecode(raw) as Map));
      return result.matches(profile.schoolId, profile.campusId, coord) ? result : null;
    } catch (_) { return null; }
  }

  Future<void> writeCache(StudentProfile profile, CampusWeatherSnapshot value) =>
    _prefs.setString(_key(profile, value.coordinates), jsonEncode(value.toJson()));

  void dispose() { if (_ownsClient) _client.close(); }
}

/// Shared UI state for the Home summary and full Weather tab. No request is
/// ever initiated from build(); pending work is ignored after disposal.
class CampusWeatherController extends ChangeNotifier {
  CampusWeatherController({required this.profile, OpenMeteoWeatherRepository? repository,
    Future<CampusCoordinates?> Function(StudentProfile)? coordinateResolver,
    bool previewMode = false, DateTime Function()? previewClock,
    WeatherPreviewScenario initialPreviewScenario = WeatherPreviewScenario.sunnyDay,
    this.previewRecovered = false, this.previewCampusCodes,
    this.onPreviewRecovered})
    : previewScenario = initialPreviewScenario, _previewMode = kDebugMode && previewMode,
        repository = repository ?? OpenMeteoWeatherRepository(clock: kDebugMode && previewMode ? previewClock : null),
      _ownsRepository = repository == null,
      _coordinateResolver = coordinateResolver ?? resolveCampusCoordinates;

  final StudentProfile profile;
  final bool _previewMode;
  bool get isPreviewMode => _previewMode;
  WeatherPreviewScenario previewScenario;
  bool previewRecovered;
  final Map<String, int>? previewCampusCodes;
  final VoidCallback? onPreviewRecovered;
  final OpenMeteoWeatherRepository repository;
  final bool _ownsRepository;
  final Future<CampusCoordinates?> Function(StudentProfile) _coordinateResolver;
  CampusCoordinates? coordinates;
  CampusWeatherSnapshot? snapshot;
  bool busy = false;
  bool failed = false;
  bool noCoordinates = false;
  bool resolving = true;
  bool _disposed = false;
  Future<void>? _initialization;
  Future<bool>? _activeFetch;
  DateTime? _lastAttempt;
  DateTime? _lastManual;
  Timer? _previewDelay;

  bool get initialized => _initialization != null;
  bool get fresh => snapshot?.isFresh(repository.now()) ?? false;
  bool get stale => snapshot != null && !fresh;
  bool get unavailable => !busy && snapshot == null;
  bool get isPreviewCampus => profile.schoolId.startsWith('preview-');

  void _notify() { if (!_disposed) notifyListeners(); }

  Future<void> initialize() => _initialization ??= _loadInitial();

  Future<void> _loadInitial() async {
    if (_previewMode) {
      _applyPreviewScene();
      return;
    }
    try {
      coordinates = await _coordinateResolver(profile);
      if (_disposed) return;
      resolving = false;
      if (coordinates == null || !coordinates!.valid) {
        noCoordinates = true;
        _notify();
        return;
      }
      snapshot = await repository.readCache(profile, coordinates!);
      if (_disposed) return;
      _notify();
      if (!fresh) await _request();
    } catch (_) {
      if (_disposed) return;
      resolving = false;
      failed = true;
      _notify();
    }
  }

  Future<bool> ensureFresh() async {
    await initialize();
    if (_previewMode) return snapshot?.current != null && !failed;
    if (_disposed || noCoordinates) return false;
    if (fresh && !failed) return true;
    final time = repository.now();
    if (_lastAttempt != null && time.difference(_lastAttempt!) < const Duration(minutes: 3)) {
      return fresh && !failed;
    }
    return _request();
  }

  Future<bool> refresh({bool manual = false}) async {
    await initialize();
    if (_previewMode) {
      if (manual && previewScenario.group == WeatherPreviewGroup.availability &&
          previewScenario != WeatherPreviewScenario.invalidCoordinates) {
        previewRecovered = true;
        onPreviewRecovered?.call();
        _applyPreviewScene();
      }
      return snapshot?.current != null && !failed;
    }
    if (_disposed || noCoordinates) return false;
    if (!manual) return ensureFresh();
    if (_activeFetch != null) return _activeFetch!;
    final time = repository.now();
    if ((_lastManual != null && time.difference(_lastManual!) < const Duration(seconds: 3)) ||
        (_lastAttempt != null && time.difference(_lastAttempt!) < const Duration(seconds: 3))) {
      return fresh && !failed;
    }
    _lastManual = time;
    return _request();
  }

  /// Only for interactive development QA. No HTTP, no cache writes and no
  /// unknown coordinates are resolved while in this mode.
  void setPreviewScenario(WeatherPreviewScenario scene) {
    if (!_previewMode || _disposed) return;
    previewScenario = scene;
    previewRecovered = false;
    _applyPreviewScene();
  }

  void _applyPreviewScene() {
    _previewDelay?.cancel();
    snapshot = buildSimulatedWeather(scene: previewScenario, profile: profile, now: repository.now(),
      recovered: previewRecovered, campusCodes: previewCampusCodes);
    resolving = !previewRecovered && (previewScenario == WeatherPreviewScenario.loading || previewScenario == WeatherPreviewScenario.delayed);
    busy = resolving;
    failed = !previewRecovered && (previewScenario == WeatherPreviewScenario.apiUnavailable ||
      previewScenario == WeatherPreviewScenario.offlineWithCache || previewScenario == WeatherPreviewScenario.invalidPayload);
    noCoordinates = previewScenario == WeatherPreviewScenario.invalidCoordinates;
    if (previewScenario == WeatherPreviewScenario.delayed && !previewRecovered) {
      _previewDelay = Timer(const Duration(seconds: 2), () {
        if (_disposed || previewScenario != WeatherPreviewScenario.delayed) return;
        // Keep selected case identity, resolve its delayed payload once.
        previewRecovered = true;
        onPreviewRecovered?.call();
        snapshot = buildSimulatedWeather(scene: previewScenario,
          profile: profile, now: repository.now(), recovered: true, campusCodes: previewCampusCodes);
        busy = false; resolving = false; failed = false;
        _notify();
      });
    }
    _notify();
  }

  Future<bool> _request() {
    if (_activeFetch != null) return _activeFetch!;
    if (_disposed || coordinates == null) return Future.value(false);
    final future = _runRequest();
    _activeFetch = future;
    future.whenComplete(() {
      if (identical(_activeFetch, future)) _activeFetch = null;
    });
    return future;
  }

  Future<bool> _runRequest() async {
    _lastAttempt = repository.now();
    busy = true;
    _notify();
    try {
      final result = await repository.fetch(profile, coordinates!);
      if (_disposed) return false;
      if (!result.matches(profile.schoolId, profile.campusId, coordinates!)) {
        throw const WeatherUnavailable('Wrong campus response');
      }
      snapshot = result;
      failed = false;
      try { await repository.writeCache(profile, result); } catch (_) {
        // A storage failure must never invalidate a successful real forecast.
      }
      if (_disposed) return false;
      return true;
    } catch (_) {
      if (_disposed) return false;
      failed = true;
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _previewDelay?.cancel();
    if (_ownsRepository) repository.dispose();
    super.dispose();
  }
}
