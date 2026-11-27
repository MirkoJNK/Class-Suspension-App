import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ready_to_go/src/data/settings_store.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';

class MemoryAsyncPreferences extends SharedPreferencesAsync {
  final Map<String, String> values = {};
  bool failWrite = false;
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async {
    if (failWrite) throw StateError('Storage unavailable');
    values[key] = value;
  }
  @override
  Future<void> remove(String key) async { values.remove(key); }
}

const previous = StudentProfile(schoolId: 'usc', schoolName: 'University of San Carlos',
  campusId: 'tc', campusName: 'Talamban', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: true,
  notificationPermission: NotificationPermissionState.denied);

void main() {
  test('legacy saved profile migrates once; second load does not overwrite', () async {
    final prefs = MemoryAsyncPreferences();
    final store = SettingsStore(prefs: prefs);
    final one = await store.loadOrMigrate(previous);
    expect(one.follows, hasLength(1));
    expect(one.activeFollow?.campusId, 'tc');
    expect(one.preferences.suspensionNotifications, true);
    expect(one.preferences.reminderEnabled, false);
    final second = await store.loadOrMigrate(previous);
    expect(second.toJson(), one.toJson());
  });

  test('local saved changes persist across new store instances', () async {
    final prefs = MemoryAsyncPreferences();
    final a = SettingsStore(prefs: prefs);
    final original = await a.loadOrMigrate(previous);
    await a.save(original.withPreferences(original.preferences.copyWith(
      reminderEnabled: true, reminderMinutes: 415, skipWeekends: false)));
    final restored = await SettingsStore(prefs: prefs).load();
    expect(restored?.preferences.readableTime, '6:55 AM');
    expect(restored?.preferences.skipWeekends, false);
  });

  test('failed writes do not claim a committed new preference', () async {
    final prefs = MemoryAsyncPreferences();
    final store = SettingsStore(prefs: prefs);
    final previousState = await store.loadOrMigrate(previous);
    prefs.failWrite = true;
    await expectLater(store.save(previousState.withPreferences(
      previousState.preferences.copyWith(reminderEnabled: true))), throwsStateError);
    prefs.failWrite = false;
    expect((await store.load())?.preferences.reminderEnabled, false);
  });
}
