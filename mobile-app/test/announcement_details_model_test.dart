import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/announcements/announcement_details_screen.dart';

const selected = StudentProfile(
  schoolId: 'usc', schoolName: 'University of San Carlos',
  campusId: 'talamban', campusName: 'Talamban Campus',
  city: 'Cebu City', educationLevel: 'college',
  notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

HomeNotice fixture({
  CampusCoverage? coverage,
  List<String> campusIds = const ['talamban', 'south'],
  String? startDate,
  String? endDate,
  DateTime? start,
  DateTime? end,
  bool cached = false,
}) => HomeNotice(
  id: 'notice-1', title: 'Test announcement',
  issuer: 'Campus office', message: 'First paragraph.\n\nSecond paragraph.',
  publishedAt: DateTime.parse('2026-11-22T06:10:00+08:00'),
  schoolIds: const ['usc'], campusIds: campusIds,
  campusCoverage: coverage, levelIds: const ['college'],
  category: NoticeCategory.classSuspension, classMode: 'Face-to-face',
  effectiveStartDate: startDate, effectiveEndDate: endDate,
  effectiveStart: start, effectiveEnd: end,
  cached: cached,
);

Map<String, dynamic> payload() => {
  'official': true, 'id': 'notice-1', 'title': 'Test announcement',
  'issuer': 'Campus office', 'message': 'First paragraph.\n\nSecond paragraph.',
  'publishedAt': '2026-11-22T06:10:00+08:00',
  'schoolIds': ['usc'], 'campusIds': ['talamban', 'south'],
  'campusCoverage': 'targeted', 'levelIds': ['college'],
  'category': 'classSuspension', 'classMode': 'Face-to-face',
};

void main() {
  test('subset affects selected campus, summary shows ONLY own campus', () {
    final notice = fixture(coverage: CampusCoverage.targeted);
    expect(notice.appliesTo(selected), isTrue);
    final rows = noticeScopeRows(notice, selected);
    expect(rows.where((r) => r.label == 'Your campus').single.value,
      'Talamban Campus');
    expect(rows.any((r) => r.value.contains('South')), isFalse);
    expect(rows.any((r) => r.label == 'Education level'), isTrue);
    expect(notice.message, contains('Second paragraph.'));
  });

  test('all campuses is EXPLICIT, not guessed from a list or absence', () {
    final universal = fixture(coverage: CampusCoverage.all, campusIds: const []);
    expect(universal.appliesTo(selected), isTrue);
    expect(noticeScopeRows(universal, selected)
      .where((r) => r.label == 'Campus').single.value, 'All campuses');
    final unknown = fixture(campusIds: const []);
    expect(unknown.appliesTo(selected), isFalse);
    expect(noticeScopeRows(unknown, selected)
      .any((r) => r.value == 'All campuses'), isFalse);
    final wrong = fixture(coverage: CampusCoverage.targeted,
      campusIds: const ['south']);
    expect(wrong.appliesTo(selected), isFalse);
  });

  test('official and cached notice scope and precision round-trip', () {
    final json = payload()..['effectiveStartDate'] = '2026-11-23';
    final parsed = HomeNotice.fromJson(json);
    expect(parsed.effectiveStartDate, '2026-11-23');
    expect(parsed.category, NoticeCategory.classSuspension);
    final cached = HomeNotice.fromCacheJson(parsed.toCacheJson());
    expect(cached.cached, isTrue);
    expect(cached.effectiveStartDate, '2026-11-23');
    expect(cached.resolvedCampusCoverage, CampusCoverage.targeted);
    expect(cached.appliesTo(selected), isTrue);
    final all = HomeNotice.fromJson({
      ...json, 'campusIds': <String>[], 'campusCoverage': 'all',
    });
    expect(HomeNotice.fromCacheJson(all.toCacheJson())
      .resolvedCampusCoverage, CampusCoverage.all);
  });

  test('unknown campus authority rejects invented universality', () {
    expect(HomeNotice.fromJson({
      ...payload(), 'campusIds': <String>[], 'campusCoverage': null,
    }).appliesTo(selected), isFalse);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'campusCoverage': 'all',
    }), throwsFormatException);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'campusCoverage': 'targeted', 'campusIds': <String>[],
    }), throwsFormatException);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'official': false,
    }), throwsFormatException);
  });

  test('date-only effective information never invents hours', () {
    final one = fixture(startDate: '2026-11-23');
    final effective = noticeEffectiveInfo(one)!;
    expect(effective.label, 'Effective date');
    expect(effective.value, 'November 23, 2026');
    expect(effective.value, isNot(contains('AM')));
    expect(effective.value, isNot(contains('12:00')));
    final range = noticeEffectiveInfo(fixture(
      startDate: '2026-11-23', endDate: '2026-11-25'))!;
    expect(range.label, 'Effective period');
    expect(range.value, 'November 23, 2026 – November 25, 2026');
    expect(noticeEffectiveInfo(fixture()), isNull);
    expect(noticeEffectiveInfo(fixture(endDate: '2026-11-25'))!.label,
      'Effective until');
  });

  test('exact starts, ends and cross-month Philippine times remain precise', () {
    final start = DateTime.parse('2026-11-30T23:30:00+08:00');
    final end = DateTime.parse('2026-12-01T01:15:00+08:00');
    final effective = noticeEffectiveInfo(fixture(start: start, end: end))!;
    expect(effective.label, 'Effective period');
    expect(effective.value, contains('November 30, 2026 at 11:30 PM'));
    expect(effective.value, contains('December 1, 2026 at 1:15 AM'));
    expect(noticeEffectiveInfo(fixture(start: start))!.label, 'Effective from');
    expect(noticeEffectiveInfo(fixture(end: end))!.label, 'Effective until');
  });

  test('invalid date/time ranges and precision conflicts are rejected', () {
    expect(() => HomeNotice.fromJson({
      ...payload(), 'effectiveStartDate': '2026-02-30',
    }), throwsFormatException);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'effectiveStartDate': '2026-11-25',
      'effectiveEndDate': '2026-11-23',
    }), throwsFormatException);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'effectiveStart': '2026-11-22T06:00:00+08:00',
      'effectiveEnd': '2026-11-22T05:59:00+08:00',
    }), throwsFormatException);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'effectiveStartDate': '2026-11-23',
      'effectiveEnd': '2026-11-23T06:00:00+08:00',
    }), throwsFormatException);
    expect(() => HomeNotice.fromJson({
      ...payload(), 'publishedAt': '2026-11-22T06:10:00',
    }), throwsFormatException);
  });

  test('published date is not an inferred effective period', () {
    final parsed = HomeNotice.fromJson(payload());
    expect(parsed.publishedAt, isNotNull);
    expect(noticeEffectiveInfo(parsed), isNull);
    expect(formatAnnouncementTimestamp(parsed.publishedAt),
      'November 22, 2026 at 6:10 AM');
  });
}
