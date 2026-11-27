import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/domain/settings_models.dart';
import 'package:ready_to_go/src/features/feed/feed_effective_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_query.dart';
import 'package:ready_to_go/src/theme/announcement_semantics.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

final now = DateTime.utc(2026, 11, 26, 5); // 1 PM in Cebu
const student = StudentProfile(
  schoolId: 'usc-preview', schoolName: 'University of San Carlos',
  campusId: 'usc-talamban', campusName: 'Talamban', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

HomeNotice notice(String id, {AnnouncementType type = AnnouncementType.classSuspension,
    DateTime? published, DateTime? start, DateTime? end,
    String? startDate, String? endDate,
    NoticeLifecycle lifecycle = NoticeLifecycle.published}) => HomeNotice(
  id: id, title: 'Sample $id', issuer: 'Sample school', message: 'Sample message',
  publishedAt: published ?? now.subtract(const Duration(hours: 4)),
  effectiveStart: start, effectiveEnd: end,
  effectiveStartDate: startDate, effectiveEndDate: endDate,
  announcementType: type, issuerType: 'school', issuerOrganizationId: student.schoolId,
  schoolIds: const ['usc-preview'], campusIds: const ['usc-talamban'],
  campusCoverage: CampusCoverage.targeted, levelIds: const ['college'],
  lifecycle: lifecycle,
);

void main() {
  test('expired yesterday suspensions/emergencies are historical, never featured', () {
    final old = notice('old', start: now.subtract(const Duration(days: 2)),
      end: now.subtract(const Duration(days: 1)));
    final emergency = notice('emergency', type: AnnouncementType.emergency,
      start: now.subtract(const Duration(days: 2)), end: now.subtract(const Duration(days: 1)));
    final available = filterFeedArchive([old, emergency], student, const FeedQuery());
    final result = selectEffectiveFeed(available, now);
    expect(result.featured, isNull);
    expect(result.others.map((n) => n.id).toSet(), {'old', 'emergency'});
    expect(activeEmergency(available, student, now), isNull);
  });

  test('newest published CURRENT notice features once, others remain accessible', () {
    final earlier = notice('earlier', start: now.subtract(const Duration(hours: 3)),
      end: now.add(const Duration(hours: 1)));
    final latest = notice('latest', published: now.subtract(const Duration(minutes: 10)),
      type: AnnouncementType.resumption,
      start: now.subtract(const Duration(minutes: 20)),
      end: now.add(const Duration(hours: 2)));
    final result = selectEffectiveFeed([earlier, latest], now);
    expect(result.featured?.id, 'latest');
    expect(result.others.map((n) => n.id), ['earlier']);
  });

  test('exact start inclusive, exact end exclusive', () {
    final item = notice('boundary', start: now, end: now.add(const Duration(hours: 1)));
    expect(noticeCurrentlyEffective(item, now), true);
    expect(noticeCurrentlyEffective(item, now.add(const Duration(hours: 1))), false);
  });

  test('Manila date-only retains calendar precision around midnight', () {
    final item = notice('date', published: DateTime.utc(2026, 11, 25, 12),
      startDate: '2026-11-26', endDate: '2026-11-26');
    expect(noticeCurrentlyEffective(item, DateTime.utc(2026, 11, 25, 15, 59)), false);
    expect(noticeCurrentlyEffective(item, DateTime.utc(2026, 11, 25, 16)), true);
    expect(noticeCurrentlyEffective(item, DateTime.utc(2026, 11, 26, 15, 59)), true);
    expect(noticeCurrentlyEffective(item, DateTime.utc(2026, 11, 26, 16)), false);
  });

  test('unknown expiry is never indefinite featured', () {
    final item = notice('unknown', start: now.subtract(const Duration(hours: 3)));
    expect(noticeCurrentlyEffective(item, now), false);
    expect(selectEffectiveFeed([item], now).featured, isNull);
  });

  test('future published notice starts later but never hijacks current status', () {
    final item = notice('future', start: now.add(const Duration(hours: 2)),
      end: now.add(const Duration(hours: 4)));
    expect(noticeStartsLater(item, now), true);
    expect(selectEffectiveFeed([item], now).featured, isNull);
    expect(selectEffectiveFeed([item], now).others.single.id, 'future');
    expect(nextFeedBoundary([item], now), item.effectiveStart);
  });

  test('unpublished and cancelled notices never feature', () {
    for (final lifecycle in [NoticeLifecycle.draft, NoticeLifecycle.scheduled,
      NoticeLifecycle.cancelled, NoticeLifecycle.retracted, NoticeLifecycle.resolved]) {
      final item = notice(lifecycle.name, lifecycle: lifecycle,
        start: now.subtract(const Duration(hours: 1)),
        end: now.add(const Duration(hours: 1)));
      expect(noticeCurrentlyEffective(item, now), false);
      expect(item.appliesTo(student), false);
    }
  });

  test('six current type IDs serialize and preserve legacy classifications', () {
    expect(AnnouncementType.values.length, 6);
    expect(AnnouncementType.partialSuspension.id, 'partial_suspension');
    for (final type in AnnouncementType.values) {
      final restored = HomeNotice.fromCacheJson(notice(type.id, type: type).toCacheJson());
      expect(restored.announcementType, type);
      expect(restored.typeLabel, type.label);
    }
    final legacy = HomeNotice(id: 'legacy', title: 'Old category',
      issuer: 'School', message: 'Existing record', publishedAt: now,
      category: NoticeCategory.advisory);
    expect(HomeNotice.fromCacheJson(legacy.toCacheJson()).typeLabel, 'Advisory');
  });

  test('resumption green and partial amber exactly share status-hero tokens', () {
    final resumption = noticeSemantic(notice('resume', type: AnnouncementType.resumption));
    final partial = noticeSemantic(notice('partial', type: AnnouncementType.partialSuspension));
    expect(resumption.background, ReadyColors.green);
    expect(partial.background, ReadyColors.partialAmber);
    expect(ReadyColors.partialAmber.value, 0xFFE9AF48);
    final distinct = AnnouncementType.values.map((t) =>
      noticeSemantic(notice(t.id, type: t)).background.value).toSet();
    expect(distinct.length, 6);
  });

  test('multiple follows preserve stable ordering, active identity and preferences', () {
    final a = FollowedCampus.fromProfile(student);
    const b = FollowedCampus(schoolId: 'ctu-cebu-fixture',
      schoolName: 'Cebu Technological University', campusId: 'ctu-cebu-main',
      campusName: 'Main Campus', city: 'Cebu City', educationLevel: 'college');
    const c = FollowedCampus(schoolId: 'usc-preview', schoolName: 'University of San Carlos',
      campusId: 'usc-downtown', campusName: 'Downtown', city: 'Cebu City',
      educationLevel: 'graduate');
    final original = SettingsSnapshot(follows: [a, b, c], activeId: a.id,
      preferences: const SettingsPreferences(weatherNotifications: true));
    final second = original.viewing(b.id);
    final third = second.viewing(c.id);
    expect(third.activeFollow?.campusId, 'usc-downtown');
    expect(third.follows.map((f) => f.id), [a.id, b.id, c.id]);
    expect(third.preferences.weatherNotifications, true);
    final restored = SettingsSnapshot.fromJson(third.toJson());
    expect(restored.activeId, c.id);
    expect(restored.viewing(a.id).activeId, a.id);
  });
}
