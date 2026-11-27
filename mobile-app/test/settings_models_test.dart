import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/settings_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';

const usc = StudentProfile(schoolId: 'usc', schoolName: 'University of San Carlos',
  campusId: 'tc', campusName: 'Talamban', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: true,
  notificationPermission: NotificationPermissionState.denied);
const uc = StudentProfile(schoolId: 'uc', schoolName: 'University of Cebu',
  campusId: 'main', campusName: 'Main Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

void main() {
  test('multiple followed campuses persist their own identities', () {
    final a = FollowedCampus.fromProfile(usc);
    final b = FollowedCampus.fromProfile(uc);
    final state = SettingsSnapshot(follows: [a], activeId: a.id,
      preferences: const SettingsPreferences()).withAdded(b);
    final restored = SettingsSnapshot.fromJson(state.toJson());
    expect(restored.follows.length, 2);
    expect(restored.activeFollow?.schoolId, 'usc');
    expect(restored.viewing(b.id).activeFollow?.schoolId, 'uc');
  });

  test('exact duplicate refused and distinct levels remain valid', () {
    final a = FollowedCampus.fromProfile(usc);
    final state = SettingsSnapshot(follows: [a], activeId: a.id,
      preferences: const SettingsPreferences());
    expect(() => state.withAdded(a), throwsStateError);
    final shs = FollowedCampus(schoolId: a.schoolId,
      schoolName: a.schoolName, campusId: a.campusId,
      campusName: a.campusName, city: a.city, educationLevel: 'shs');
    expect(state.withAdded(shs).follows.length, 2);
    expect(() => state.withEdited(a.id, shs).follows.length, returnsNormally);
  });

  test('editing and removal preserve other schools, active fallback deterministic', () {
    final a = FollowedCampus.fromProfile(usc);
    final b = FollowedCampus.fromProfile(uc);
    final state = SettingsSnapshot(follows: [a, b], activeId: a.id,
      preferences: const SettingsPreferences());
    final revised = FollowedCampus(schoolId: a.schoolId, schoolName: a.schoolName,
      campusId: 'south', campusName: 'South', city: 'Cebu City',
      educationLevel: 'college');
    final edited = state.withEdited(a.id, revised);
    expect(edited.activeFollow?.campusId, 'south');
    expect(edited.follows.last.schoolId, 'uc');
    final removed = edited.withRemoved(revised.id);
    expect(removed.activeFollow?.schoolId, 'uc');
    final empty = removed.withRemoved(b.id);
    expect(empty.follows, isEmpty);
    expect(empty.activeFollow, isNull);
  });

  test('reminder settings survive serialization and keep time when off', () {
    final preferences = const SettingsPreferences().copyWith(
      reminderEnabled: true, reminderMinutes: 390,
      skipWeekends: false, suspensionNotifications: true);
    final state = SettingsSnapshot(follows: [FollowedCampus.fromProfile(usc)],
      activeId: FollowedCampus.fromProfile(usc).id,
      preferences: preferences.copyWith(reminderEnabled: false));
    final restored = SettingsSnapshot.fromJson(state.toJson());
    expect(restored.preferences.readableTime, '6:30 AM');
    expect(restored.preferences.skipWeekends, false);
    expect(restored.preferences.reminderEnabled, false);
    expect(restored.preferences.suspensionNotifications, true);
    expect(const SettingsPreferences().readableTime, '5:30 AM');
  });

  test('malformed stored identity and reminder time fail clearly', () {
    final a = FollowedCampus.fromProfile(usc);
    expect(() => SettingsSnapshot(follows: [a], activeId: 'wrong',
      preferences: const SettingsPreferences()), throwsFormatException);
    final state = SettingsSnapshot(follows: [a], activeId: a.id,
      preferences: const SettingsPreferences());
    final raw = state.toJson();
    (raw['preferences'] as Map<String, dynamic>)['reminderMinutes'] = 1441;
    expect(() => SettingsSnapshot.fromJson(raw), throwsFormatException);
  });
}
