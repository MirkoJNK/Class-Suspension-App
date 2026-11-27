import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';

const profile = StudentProfile(schoolId: 's1', schoolName: 'Test School',
  campusId: 'c1', campusName: 'North Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

void main() {
  test('verified status needs explicit approved resolver and true official response', () {
    final sample = <String, dynamic>{
      'official': true, 'resolverApproved': true,
      'state': 'suspended', 'issuer': 'Verified test authority',
      'schoolId': 's1', 'campusId': 'c1', 'levelId': 'college',
      'checkedAt': '2026-11-21T04:30:00+08:00',
      'updatedAt': '2026-11-21T03:50:00+08:00',
      'affectedScope': 'College, whole day',
    };
    final result = HomeStatus.fromJson(sample);
    expect(result.state, ClassState.suspended);
    expect(result.affectedScope, 'College, whole day');
    expect(result.checkedAt, isNotNull);
    expect(() => HomeStatus.fromJson({...sample, 'resolverApproved': false}),
      throwsFormatException);
    expect(() => HomeStatus.fromJson({...sample, 'checkedAt': '2026-11-21T04:30:00'}),
      throwsFormatException);
    expect(() => HomeStatus.fromJson({...sample, 'affectedScope': null}),
      throwsFormatException);
  });

  test('updates filter by campus and newest-first, maximum two', () {
    final notices = <HomeNotice>[
      HomeNotice(id: 'old', title: 'Old', issuer: 'Issuer', message: 'Message',
        publishedAt: DateTime.utc(2026, 11, 18), campusIds: const ['c1'],
        schoolIds: const ['s1'], levelIds: const ['college']),
      HomeNotice(id: 'other', title: 'Other campus', issuer: 'Issuer', message: 'Message',
        publishedAt: DateTime.utc(2026, 11, 22), campusIds: const ['c2'],
        schoolIds: const ['s1'], levelIds: const ['college']),
      HomeNotice(id: 'new', title: 'New', issuer: 'Issuer', message: 'Message',
        publishedAt: DateTime.utc(2026, 11, 20), campusIds: const ['c1'],
        schoolIds: const ['s1'], levelIds: const ['college']),
      HomeNotice(id: 'middle', title: 'Middle', issuer: 'Issuer', message: 'Message',
        publishedAt: DateTime.utc(2026, 11, 19), campusIds: const ['c1'],
        schoolIds: const ['s1'], levelIds: const ['college']),
    ];
    expect(relevantRecentNotices(notices, profile).map((e) => e.id),
      ['new', 'middle']);
  });

  test('emergency requires applicability and non-expired effective window', () {
    final alert = HomeNotice(id: 'alert', title: 'Alert', issuer: 'Issuer',
      message: 'Safety instructions', publishedAt: DateTime.utc(2026, 11, 21),
      emergency: true, campusIds: const ['c1'],
      schoolIds: const ['s1'], levelIds: const ['college'],
      effectiveStart: DateTime.utc(2026, 11, 21),
      effectiveEnd: DateTime.utc(2026, 11, 22));
    expect(activeEmergency([alert], profile, DateTime.utc(2026, 11, 21, 7))?.id,
      'alert');
    expect(activeEmergency([alert], profile, DateTime.utc(2026, 11, 23)),
      isNull);
    expect(activeEmergency([alert], profile, DateTime.utc(2026, 11, 20)),
      isNull);
  });

  test('cache status always becomes cached, never live', () {
    final status = HomeStatus(state: ClassState.ongoing, issuer: 'Test issuer',
      checkedAt: DateTime.utc(2026, 11, 20));
    final restored = HomeStatus.fromCacheJson(status.toCacheJson());
    expect(restored.cached, isTrue);
    expect(restored.checkedAt, status.checkedAt);
  });
}
