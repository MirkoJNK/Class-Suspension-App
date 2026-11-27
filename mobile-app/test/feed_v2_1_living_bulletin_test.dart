import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_screen.dart';
import 'package:ready_to_go/src/features/feed/feed_notice_components.dart';
import 'package:ready_to_go/src/features/feed/living_announcement_paper.dart';
import 'package:ready_to_go/src/features/announcements/announcement_details_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

const _profile = StudentProfile(
  schoolId: 'usc', schoolName: 'University of San Carlos',
  campusId: 'talamban', campusName: 'Talamban Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested,
);

HomeNotice _notice(int index, {String? message, NoticeCategory? category}) =>
  HomeNotice(
    id: 'n$index', title: 'Official notice $index',
    issuer: 'Campus Office',
    message: message ?? 'Actual official body $index',
    effectiveStart: DateTime.now().subtract(const Duration(hours: 1)),
    effectiveEnd: DateTime.now().add(const Duration(hours: 2)),
    publishedAt: DateTime.utc(2026, 11, 23)
      .subtract(Duration(days: index)),
    category: category,
    schoolIds: const ['usc'], campusIds: const ['talamban'],
    campusCoverage: CampusCoverage.targeted,
    levelIds: const ['college'],
  );

Future<void> _mount(WidgetTester tester, List<HomeNotice> notices,
    {ValueChanged<HomeNotice>? onOpen}) async {
  await tester.pumpWidget(MaterialApp(theme: readyTheme(),
    home: Scaffold(body: FeedScreen(
      profile: _profile, notices: notices, phase: LoadPhase.ready,
      active: false, onOpenNotice: onOpen ?? (_) {},
      onRefresh: () async => true))));
  await tester.pump();
}

void main() {
  test('verbatim official preview normalizes whitespace only', () {
    expect(feedOfficialExcerpt('  University  advisory\nfor  Monday.  '),
      'University advisory for Monday.');
    expect(feedOfficialExcerpt(' \n \t'), isNull);
    expect(feedOfficialExcerpt('Avoid travel; classes are suspended.'),
      'Avoid travel; classes are suspended.');
  });

  testWidgets('featured editorial card has a living paper, official body and read affordance',
      (tester) async {
    await _mount(tester, [_notice(0,
      message: 'The campus office announced an authentic schedule update.',
      category: NoticeCategory.advisory)]);
    expect(find.text('Talamban Campus, Cebu City'), findsOneWidget);
    expect(find.byType(FeedNoticeCard), findsOneWidget);
    expect(find.byType(LivingAnnouncementPaper), findsOneWidget);
    expect(find.text('The campus office announced an authentic schedule update.'),
      findsOneWidget);
    expect(find.text('Read announcement'), findsOneWidget);
    expect(find.text('Advisory'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blank official message produces no fabricated excerpt',
      (tester) async {
    await _mount(tester, [_notice(0, message: '   ')]);
    expect(feedOfficialExcerpt('   '), isNull);
    expect(find.text('Official notice 0'), findsOneWidget);
    expect(find.text('Read announcement'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one latest, three recent, history after fourth',
      (tester) async {
    await _mount(tester, List.generate(30, _notice));
    expect(find.byType(FeedNoticeCard), findsOneWidget);
    expect(find.byType(FeedCompactNoticeRow), findsNWidgets(3));
    expect(find.text('Official notice 0'), findsOneWidget);
    expect(find.text('Official notice 3'), findsOneWidget);
    expect(find.text('Official notice 4'), findsNothing);
    expect(find.text('Browse older announcements'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('featured tap opens once, even on an immediate second tap',
      (tester) async {
    var opened = 0;
    await _mount(tester, [_notice(0)], onOpen: (_) => opened++);
    await tester.tap(find.byType(FeedNoticeCard));
    await tester.pump();
    expect(opened, 1);
    await tester.tap(find.byType(FeedNoticeCard));
    await tester.pump();
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paper pickup begins before existing Details route is shown',
      (tester) async {
    final notice = _notice(0);
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: Builder(builder: (parentContext) => Scaffold(body: FeedNoticeCard(
        notice: notice,
        active: false,
        onTap: () => Navigator.of(parentContext).push(MaterialPageRoute<void>(
          builder: (_) => AnnouncementDetailsScreen(
            notice: notice, profile: _profile))),
      )))));
    await tester.tap(find.text('Read announcement'));
    // The route starts immediately and uses the original reading screen.
    await tester.pump();
    expect(find.byType(AnnouncementDetailsScreen), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FeedNoticeCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paper pauses off-tab and reduced motion remains static',
      (tester) async {
    final key = GlobalKey<LivingAnnouncementPaperState>();
    Widget fixture({required bool enabled, bool reduced = false}) =>
      MaterialApp(home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: TickerMode(enabled: enabled,
          child: Scaffold(body: LivingAnnouncementPaper(
            key: key, active: true)))));
    await tester.pumpWidget(fixture(enabled: false));
    expect(key.currentState!.debugIdling, isFalse);
    await tester.pumpWidget(fixture(enabled: true));
    await tester.pump();
    expect(key.currentState!.debugIdling, isTrue);
    await tester.pumpWidget(fixture(enabled: true, reduced: true));
    await tester.pump();
    expect(key.currentState!.debugIdling, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('real category is treated seriously, not inferred from title',
      (tester) async {
    await _mount(tester, [_notice(0,
      category: NoticeCategory.classSuspension,
      message: 'Officially suspended classes for the affected level.')]);
    expect(find.text('Class suspension'), findsOneWidget);
    expect(find.text('Officially suspended classes for the affected level.'),
      findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
