import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';

void main() {
  const talamban = Campus(
    id: 'campus-a', name: 'Campus A', city: 'Cebu City',
    levels: [EducationLevel.college],
  );
  const downtown = Campus(
    id: 'campus-b', name: 'Campus B', city: 'Cebu City',
    levels: [EducationLevel.juniorHigh, EducationLevel.seniorHigh],
  );
  const schoolA = School(id: 'school-a', name: 'School A', campuses: [talamban, downtown]);
  const schoolB = School(id: 'school-b', name: 'School B', campuses: [downtown]);

  test('cannot finish without valid school campus and level', () {
    final selection = SetupSelection();
    expect(selection.isValid, false);
    selection.chooseSchool(schoolA);
    expect(selection.canContinueFromSchool, true);
    expect(selection.canContinueFromCampus, false);
    selection.chooseCampus(talamban);
    expect(selection.canContinueFromLevel, false);
    selection.chooseLevel(EducationLevel.college);
    expect(selection.isValid, true);
  });

  test('changing school clears downstream choices', () {
    final selection = SetupSelection()
      ..chooseSchool(schoolA)
      ..chooseCampus(talamban)
      ..chooseLevel(EducationLevel.college);
    selection.chooseSchool(schoolB);
    expect(selection.campus, isNull);
    expect(selection.level, isNull);
    expect(selection.isValid, false);
  });

  test('changing campus clears level', () {
    final selection = SetupSelection()
      ..chooseSchool(schoolA)
      ..chooseCampus(talamban)
      ..chooseLevel(EducationLevel.college);
    selection.chooseCampus(downtown);
    expect(selection.level, isNull);
    expect(selection.canContinueFromLevel, false);
  });

  test('cannot pick unsupported campus or level', () {
    final selection = SetupSelection()..chooseSchool(schoolB);
    expect(() => selection.chooseCampus(talamban), throwsStateError);
    selection.chooseCampus(downtown);
    expect(() => selection.chooseLevel(EducationLevel.college), throwsStateError);
  });

  test('profile derives city and never claims permission granted', () {
    final selection = SetupSelection()
      ..chooseSchool(schoolA)
      ..chooseCampus(talamban)
      ..chooseLevel(EducationLevel.college);
    selection.notificationRequested = true;
    final saved = selection.commit(
      notificationPermission: NotificationPermissionState.denied,
    );
    expect(saved.city, 'Cebu City');
    expect(saved.notificationsRequested, true);
    expect(saved.notificationPermission, NotificationPermissionState.denied);
    expect(StudentProfile.fromJson(saved.toJson()).toJson(), saved.toJson());
  });

  test('incomplete selection cannot commit', () {
    final selection = SetupSelection()..chooseSchool(schoolA);
    expect(() => selection.commit(
      notificationPermission: NotificationPermissionState.notRequested,
    ), throwsStateError);
  });
}
