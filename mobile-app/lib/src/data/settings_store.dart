import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/preview_mode.dart';
import '../domain/setup_selection.dart';
import '../domain/settings_models.dart';
import 'preview_school_catalog.dart';

/// Local, versioned storage; preview and production are strictly isolated.
/// Callers own rollback of screen state when writes fail.
class SettingsStore {
  SettingsStore({SharedPreferencesAsync? prefs, this.onChanged})
      : _prefs = prefs ?? SharedPreferencesAsync();
  final SharedPreferencesAsync _prefs;
  final void Function(SettingsSnapshot?)? onChanged;
  Future<void> _pending = Future<void>.value();
  String get _key => previewSchoolsEnabled
      ? 'ready_to_go.preview.settings.v1' : 'ready_to_go.settings.v1';

  Future<SettingsSnapshot?> load() async {
    final raw = await _prefs.getString(_key);
    if (raw == null) return null;
    final json = jsonDecode(raw);
    if (json is! Map) throw const FormatException('Damaged saved settings');
    final result = SettingsSnapshot.fromJson(Map<String, dynamic>.from(json));
    if (previewSchoolsEnabled) {
      final canonical = jsonEncode(result.toJson());
      if (canonical != raw) {
        await _prefs.setString(_key, canonical);
        if (await _prefs.getString(_key) != canonical) {
          throw StateError('Preview follows migration was not verified');
        }
      }
    }
    return result;
  }

  /// Migrates a saved single profile to one followed entry without replaying
  /// onboarding. Existing notification opt-in is preserved; reminders stay OFF.
  Future<SettingsSnapshot> loadOrMigrate(StudentProfile oldProfile) async {
    final existing = await load();
    if (existing != null) {
      // A previously followed preview campus may have been archived. Keep the
      // old reference for manual recovery; activate a newly selected valid
      // campus instead of silently resurrecting an archived choice.
      if (previewSchoolsEnabled && existing.activeFollow != null &&
          PreviewSchoolCatalog.isKnownFixtureSchool(existing.activeFollow!.schoolId) &&
          !PreviewSchoolCatalog.isSelectable(existing.activeFollow!.schoolId,
            existing.activeFollow!.campusId,
            existing.activeFollow!.educationLevel) &&
          PreviewSchoolCatalog.isSelectable(oldProfile.schoolId,
            oldProfile.campusId, oldProfile.educationLevel)) {
        final next = FollowedCampus.fromProfile(oldProfile);
        final fixed = (existing.follows.any((f) => f.id == next.id)
          ? existing : existing.withAdded(next)).viewing(next.id);
        await save(fixed);
        return fixed;
      }
      // When the previous final follow was removed, the root routed to a new
      // onboarding. That newly completed onboarding must repopulate the
      // intentionally empty following list, not restore an obsolete school.
      if (existing.follows.isNotEmpty) return existing;
      final follow = FollowedCampus.fromProfile(oldProfile);
      final repopulated = existing.withAdded(follow);
      await save(repopulated);
      return repopulated;
    }
    final follow = FollowedCampus.fromProfile(oldProfile);
    final state = SettingsSnapshot(follows: [follow], activeId: follow.id,
      preferences: SettingsPreferences(
        suspensionNotifications: oldProfile.notificationsRequested,
        weatherNotifications: oldProfile.notificationsRequested,
      ));
    await save(state);
    return state;
  }

  /// Serialize every write, including verification, to prevent lost updates.
  Future<void> save(SettingsSnapshot snapshot) {
    final work = _pending.then((_) async {
      final data = jsonEncode(snapshot.toJson());
      await _prefs.setString(_key, data);
      final after = await load();
      if (after == null || jsonEncode(after.toJson()) != data) {
        throw StateError('Settings could not be verified after saving');
      }
      onChanged?.call(snapshot);
    });
    _pending = work.then((_) {}, onError: (Object error, StackTrace trace) {});
    return work;
  }

  Future<void> clear() async {
    await _pending;
    await _prefs.remove(_key);
    onChanged?.call(null);
  }
}
