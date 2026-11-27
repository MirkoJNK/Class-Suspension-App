import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_notice_components.dart';
import 'package:ready_to_go/src/features/feed/feed_screen.dart';
import 'package:ready_to_go/src/features/feed/feed_query.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

const _profile = StudentProfile(
  schoolId: 'usc', schoolName: 'USC',
  campusId: 'talamban', campusName: 'Talamban', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

HomeNotice _notice(int index, {String? body, NoticeCategory? category}) =>
  HomeNotice(
    id: 'record-$index',
    title: 'Notice $index',
    issuer: 'University Office',
    message: body ?? 'Official update',
    effectiveStart: DateTime.now().subtract(const Duration(hours: 1)),
    effectiveEnd: DateTime.now().add(const Duration(hours: 2)),
    publishedAt: DateTime.utc(2026, 11, 22)
      .subtract(Duration(days: index)),
    category: category,
    campusCoverage: CampusCoverage.targeted,
    schoolIds: const ['usc'], campusIds: const ['talamban'],
    levelIds: const ['college']);

Future<void> _mount(WidgetTester tester, List<HomeNotice> notices) async {
  await tester.pumpWidget(MaterialApp(theme: readyTheme(),
    home: Scaffold(body: FeedScreen(
      profile: _profile,
      notices: notices,
      phase: LoadPhase.ready,
      active: false,
      onOpenNotice: (_) {},
      onRefresh: () async => true))));
  await tester.pump();
}

void main() {
  testWidgets('main Feed is one featured plus at most three rows',
      (tester) async {
    await _mount(tester, List.generate(100, _notice));
    expect(find.byType(FeedNoticeCard), findsOneWidget);
    expect(find.byType(FeedCompactNoticeRow), findsNWidgets(3));
    expect(find.text('Notice 0'), findsOneWidget);
    expect(find.text('Notice 3'), findsOneWidget);
    expect(find.text('Notice 4'), findsNothing);
    expect(find.text('Browse older announcements'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Browse action only exists when a fifth notice is available',
      (tester) async {
    for (final count in <int>[0, 1, 2, 3, 4, 5]) {
      await _mount(tester, List.generate(count, _notice));
      expect(find.byType(FeedNoticeCard),
        count == 0 ? findsNothing : findsOneWidget);
      expect(find.byType(FeedCompactNoticeRow),
        findsNWidgets(count == 0 ? 0 : (count - 1).clamp(0, 3).toInt()));
      expect(find.text('Browse older announcements'),
        count > 4 ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('history opens with month headings, and load more is explicit',
      (tester) async {
    await _mount(tester, List.generate(40, _notice));
    await tester.ensureVisible(find.text('Browse older announcements'));
    await tester.tap(find.text('Browse older announcements'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Older announcements'), findsOneWidget);
    expect(find.text('NOVEMBER 2026'), findsOneWidget);
    // First 4 notices never repeat in the history route.
    expect(find.text('Notice 0'), findsNothing);
    expect(find.text('Notice 4'), findsOneWidget);
    // 5th onward are local-paged, not all 36 history records at once.
    expect(find.text('Notice 25'), findsNothing);
    await tester.scrollUntilVisible(find.text('Load more announcements'),
      230, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Load more announcements'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('search finds an older full-body match outside first 12',
      (tester) async {
    final records = List.generate(45, (index) =>
      _notice(index, body: index == 35
        ? 'Special unique examination instructions' : 'Other notice'));
    await _mount(tester, records);
    await tester.ensureVisible(find.text('Browse older announcements'));
    await tester.tap(find.text('Browse older announcements'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byType(TextField).last, 'unique examination');
    await tester.pump();
    expect(find.text('Notice 35'), findsOneWidget);
    expect(find.text('Notice 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('history month headings derive from Manila publication date', () {
    expect(feedNoticeMonth(DateTime.utc(2026, 10, 31, 19)),
      'NOVEMBER 2026');
    expect(feedNoticeMonth(DateTime.utc(2026, 9, 30, 15)),
      'SEPTEMBER 2026');
  });

  test('category-specific history offset is applied before search', () {
    final records = List.generate(30, (index) => _notice(index,
      category: index.isEven ? NoticeCategory.classSuspension
        : NoticeCategory.advisory));
    final filtered = filterFeedArchive(records, _profile,
      const FeedQuery(category: FeedCategory.suspensions));
    expect(filtered.length, 15);
    final older = filtered.skip(4).toList();
    expect(older.first.id, 'record-8');
    expect(older.length, 11);
    expect(older.every((notice) =>
      feedMatchesNotice(notice,
        const FeedQuery(category: FeedCategory.suspensions))), isTrue);
  });
}
