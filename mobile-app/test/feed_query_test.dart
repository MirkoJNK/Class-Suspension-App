import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_query.dart';

const profile = StudentProfile(schoolId: 'usc', schoolName: 'USC',
  campusId: 'talamban', campusName: 'Talamban', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

HomeNotice n(String id, int age, {NoticeCategory? category,
  String? title, String? body, bool all = false, bool foreign = false,
  bool retracted = false, bool emergency = false}) => HomeNotice(
    id: id, title: title ?? 'Campus notice $id', issuer: 'Campus Office',
    message: body ?? 'Full message about examinations',
    publishedAt: DateTime.utc(2026, 11, 22).subtract(Duration(minutes: age)),
    category: category, emergency: emergency,
    campusCoverage: all ? CampusCoverage.all : CampusCoverage.targeted,
    campusIds: all ? const [] : foreign ? const ['south'] : const ['talamban'],
    schoolIds: const ['usc'], levelIds: const ['college'],
    retracted: retracted,
  );

void main() {
  test('returns newest first by publishedAt, with deterministic ID tie-break', () {
    final got = filterFeedArchive([n('z', 40), n('b', 20), n('a', 20), n('c', 60)],
      profile, const FeedQuery());
    expect(got.map((e) => e.id), ['a', 'b', 'z', 'c']);
  });

  test('full body and issuer search ignores case and excess whitespace', () {
    final records = [
      n('message', 10, body: 'Examination   instructions here.'),
      n('title', 20, title: 'Examination advisory', body: 'Other text'),
      n('issuer', 30, body: 'Another notice'),
    ];
    expect(filterFeedArchive(records, profile,
      const FeedQuery(search: 'EXAMINATION')).map((n) => n.id),
      ['message', 'title']);
    expect(filterFeedArchive(records, profile,
      const FeedQuery(search: 'campus office')).length, 3);
  });

  test('only official suspension category appears under Suspensions', () {
    final records = [
      n('s', 10, category: NoticeCategory.classSuspension),
      n('unknown', 20, title: 'Suspension notice', category: null),
      n('emergency', 30, category: NoticeCategory.emergency, emergency: true),
      n('advisory', 40, category: NoticeCategory.advisory),
    ];
    expect(filterFeedArchive(records, profile,
      const FeedQuery(category: FeedCategory.suspensions)).map((e) => e.id), ['s']);
    expect(filterFeedArchive(records, profile,
      const FeedQuery(category: FeedCategory.other)).map((e) => e.id),
      ['emergency', 'advisory']);
    expect(filterFeedArchive(records, profile, const FeedQuery()).length, 4);
  });

  test('untrusted campus, retractions and duplicates never leak', () {
    final records = [
      n('valid', 10), n('valid', 10), n('foreign', 2, foreign: true),
      n('retracted', 1, retracted: true), n('all', 8, all: true),
      HomeNotice(id: 'unknown-campus', title: 'Unknown', issuer: 'Office',
        publishedAt: DateTime.utc(2026, 11, 22), message: 'No scope evidence'),
    ];
    expect(filterFeedArchive(records, profile, const FeedQuery())
      .map((n) => n.id), ['all', 'valid']);
  });

  test('local slice exposes only its batch and a truthful next cursor', () {
    final archive = List.generate(76, (i) => n('$i', i));
    final p1 = sliceFeedArchive(archive, limit: 24);
    expect(p1.items.length, 24);
    expect(p1.total, 76);
    expect(p1.nextCursor, 24);
    final p2 = sliceFeedArchive(archive, offset: p1.nextCursor!, limit: 24);
    expect(p2.items.first.id, '24');
    final end = sliceFeedArchive(archive, offset: 72, limit: 24);
    expect(end.items.length, 4);
    expect(end.nextCursor, isNull);
  });
}
