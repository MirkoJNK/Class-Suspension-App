import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/preview_mode.dart';
import '../domain/home_models.dart';
import '../domain/setup_selection.dart';

class HomeDataUnavailable implements Exception {
  const HomeDataUnavailable(this.section);
  final String section;
  @override
  String toString() => 'HomeDataUnavailable($section)';
}

abstract class HomeDataSource {
  Future<HomeStatus> status(StudentProfile profile);
  Future<List<HomeNotice>> notices(StudentProfile profile);
  Future<HomeWeather> weather(StudentProfile profile);
}

/// Integration contract, not an invented source-verification system.
/// Configure ONLY an authorized HTTPS backend implementing these endpoints.
/// Server must resolve source precedence, actual applicability and status.
class HomeHttpDataSource implements HomeDataSource {
  HomeHttpDataSource({http.Client? client, String? apiBase})
    : _client = client ?? http.Client(), _base = apiBase ?? configuredDirectoryApiBaseUrl;
  final http.Client _client;
  final String _base;

  Future<dynamic> _get(StudentProfile profile, String section) async {
    if (_base.isEmpty) throw HomeDataUnavailable(section);
    try {
      final base = Uri.parse(_base);
      if (base.scheme != 'https' || base.host.isEmpty) {
        throw HomeDataUnavailable(section);
      }
      final root = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1) : base.path;
      final url = base.replace(path: '$root/v1/student/$section', queryParameters: {
        'schoolId': profile.schoolId, 'campusId': profile.campusId,
        'levelId': profile.educationLevel,
      });
      final reply = await _client.get(url).timeout(const Duration(seconds: 12));
      if (reply.statusCode != 200) throw HomeDataUnavailable(section);
      return jsonDecode(utf8.decode(reply.bodyBytes));
    } catch (_) {
      throw HomeDataUnavailable(section);
    }
  }

  @override
  Future<HomeStatus> status(StudentProfile profile) async {
    try {
      final result = await _get(profile, 'status');
      if (result is! Map) throw const FormatException('Invalid status');
      final status = HomeStatus.fromJson(Map<String, dynamic>.from(result));
      // Refuse a successful-looking status for another school/campus/level.
      if (status.schoolId != profile.schoolId ||
          status.campusId != profile.campusId ||
          status.levelId != profile.educationLevel) {
        throw const FormatException('Status scope does not match selected student');
      }
      return status;
    } catch (_) { throw const HomeDataUnavailable('status'); }
  }

  @override
  Future<List<HomeNotice>> notices(StudentProfile profile) async {
    try {
      final result = await _get(profile, 'announcements');
      if (result is! Map || result['officialScopeResolved'] != true || result['items'] is! List) {
        throw const FormatException('Untrusted announcement collection');
      }
      final parsed = (result['items'] as List).map((item) =>
        HomeNotice.fromJson(Map<String, dynamic>.from(item as Map))).toList();
      return parsed.where((item) => item.appliesTo(profile)).toList(growable: false);
    } catch (_) { throw const HomeDataUnavailable('announcements'); }
  }

  @override
  Future<HomeWeather> weather(StudentProfile profile) async {
    try {
      if (profile.city.trim().isEmpty) throw const FormatException('Missing city');
      final result = await _get(profile, 'weather');
      if (result is! Map) throw const FormatException('Invalid weather');
      final parsed = HomeWeather.fromJson(Map<String, dynamic>.from(result));
      if (parsed.city.toLowerCase() != profile.city.toLowerCase()) {
        throw const FormatException('Weather city does not match selected campus');
      }
      return parsed;
    } catch (_) { throw const HomeDataUnavailable('weather'); }
  }
}

/// Locally cached snapshots are never represented as live. Each selection
/// has an isolated key so changing campuses cannot leak prior statuses.
class HomeCacheStore {
  HomeCacheStore({SharedPreferencesAsync? prefs})
    : _prefs = prefs ?? SharedPreferencesAsync();
  final SharedPreferencesAsync _prefs;

  String _key(StudentProfile p, String section) =>
    // Compatibility v1.1: never reuse a previous school-sector/jurisdiction
    // snapshot for a changed campus or authority. Old keys remain on disk
    // for migration/recovery but are not presented as current evidence.
    'ready_to_go.home.cache.v1_1.${p.schoolId}.${p.campusId}.'
    '${p.educationLevel}.${p.schoolSector?.name ?? 'unknown'}.'
    '${p.jurisdictionId ?? 'unknown'}.$section';

  Future<void> storeStatus(StudentProfile profile, HomeStatus status) =>
    _prefs.setString(_key(profile, 'status'), jsonEncode(status.toCacheJson()));
  Future<void> storeNotices(StudentProfile profile, List<HomeNotice> notices) =>
    _prefs.setString(_key(profile, 'notices'), jsonEncode(notices.map((n) => n.toCacheJson()).toList()));
  Future<void> storeWeather(StudentProfile profile, HomeWeather weather) =>
    _prefs.setString(_key(profile, 'weather'), jsonEncode(weather.toCacheJson()));

  Future<HomeStatus?> readStatus(StudentProfile profile) async {
    try {
      final raw = await _prefs.getString(_key(profile, 'status'));
      if (raw == null) return null;
      return HomeStatus.fromCacheJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) { return null; }
  }

  Future<List<HomeNotice>?> readNotices(StudentProfile profile) async {
    try {
      final raw = await _prefs.getString(_key(profile, 'notices'));
      if (raw == null) return null;
      return (jsonDecode(raw) as List).map((e) =>
        HomeNotice.fromCacheJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) { return null; }
  }

  Future<HomeWeather?> readWeather(StudentProfile profile) async {
    try {
      final raw = await _prefs.getString(_key(profile, 'weather'));
      if (raw == null) return null;
      return HomeWeather.fromCacheJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) { return null; }
  }
}
