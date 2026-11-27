import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../domain/setup_selection.dart';
import '../config/preview_mode.dart';

class ProfileStore {
  ProfileStore({SharedPreferencesAsync? prefs})
      : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;
  // Preview selections must not be loaded as production school preferences.
  static const _productionProfileKey = 'ready_to_go.profile.v1';
  static const _previewProfileKey = 'ready_to_go.preview.profile.v1';
  String get _profileKey => previewSchoolsEnabled
      ? _previewProfileKey : _productionProfileKey;
  static const _muteKey = 'ready_to_go.audio.muted.v1';

  Future<StudentProfile?> load() async {
    final raw = await _prefs.getString(_profileKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const FormatException('Damaged saved profile');
    final profile = StudentProfile.fromJson(Map<String, dynamic>.from(decoded));
    // Idempotent migration for exact known preview fixture IDs only. Archived
    // North/South IDs remain unmodified and need student re-selection.
    if (previewSchoolsEnabled) {
      final canonical = jsonEncode(profile.toJson());
      if (canonical != raw) {
        await _prefs.setString(_profileKey, canonical);
        if (await _prefs.getString(_profileKey) != canonical) {
          throw StateError('Preview profile migration was not verified');
        }
      }
    }
    return profile;
  }

  Future<void> save(StudentProfile value) async {
    await _prefs.setString(_profileKey, jsonEncode(value.toJson()));
    final verify = await load();
    if (verify == null || jsonEncode(verify.toJson()) != jsonEncode(value.toJson())) {
      throw StateError('The saved setup could not be verified');
    }
  }

  Future<void> clearProfile() => _prefs.remove(_profileKey);

  Future<bool> isAudioMuted() async => await _prefs.getBool(_muteKey) ?? false;
  Future<void> setAudioMuted(bool muted) => _prefs.setBool(_muteKey, muted);
}
