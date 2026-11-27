import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_screen.dart';
import 'package:ready_to_go/src/features/feed/feed_filter_morph.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

const profile = StudentProfile(schoolId: 'usc', schoolName: 'USC',
  campusId: 'talamban', campusName: 'Talamban Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

HomeNotice sample(String id, {String message = 'Official message',
  NoticeCategory? category, int age = 10}) => HomeNotice(
    id: id, title: 'Notice $id', issuer: 'Campus Office', message: message,
    effectiveStart: DateTime.now().subtract(const Duration(hours: 1)),
    effectiveEnd: DateTime.now().add(const Duration(hours: 2)),
    publishedAt: DateTime.utc(2026, 11, 22).subtract(Duration(minutes: age)),
    category: category, campusCoverage: CampusCoverage.targeted,
    campusIds: const ['talamban'], schoolIds: const ['usc'],
    levelIds: const ['college']);

Future<void> mount(WidgetTester t, List<HomeNotice>? notices,
    {LoadPhase phase = LoadPhase.ready}) async {
  await t.pumpWidget(MaterialApp(theme: readyTheme(), home: Scaffold(body:
    FeedScreen(profile: profile, notices: notices, phase: phase,
      active: false, onOpenNotice: (_) {}, onRefresh: () async => true))));
  await t.pump();
}

void main() {
  testWidgets('Feed header includes real campus context, search and existing filter', (t) async {
    await mount(t, [sample('one')]);
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('Search announcements'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Talamban Campus, Cebu City'), findsOneWidget);
    expect(find.text('Applicable announcements'), findsNothing);
    expect(find.text('Notice one'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('search full body, clear query and keep no-matches state', (t) async {
    await mount(t, [sample('one', message: 'Academic EXAMINATIONS'),
      sample('two', message: 'Other notice')]);
    await t.enterText(find.byType(TextField), 'examinations');
    await t.pump();
    expect(find.text('Notice one'), findsOneWidget);
    expect(find.text('Notice two'), findsNothing);
    await t.enterText(find.byType(TextField), 'nomatch');
    await t.pump();
    expect(find.text('No matching announcements'), findsOneWidget);
    expect(find.text('nomatch'), findsOneWidget);
    await t.tap(find.byTooltip('Clear search'));
    await t.pump();
    expect(find.text('Notice two'), findsOneWidget);
  });

  testWidgets('real filter morph selects suspension and contracts back', (t) async {
    await mount(t, [sample('suspension', category: NoticeCategory.classSuspension),
      sample('advisory', category: NoticeCategory.advisory)]);
    await t.tap(find.byType(FeedFilterMorph));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Filter announcements'), findsWidgets);
    await t.tap(find.text('Class updates').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.text('Notice suspension'), findsOneWidget);
    expect(find.text('Notice advisory'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('filter overlay has valid route semantics through open and close', (t) async {
    // Regresses a Flutter framework assertion that requires a scoped
    // Semantics route to set explicitChildNodes: true.
    final semanticsHandle = t.ensureSemantics();
    try {
      await mount(t, [sample('suspension', category: NoticeCategory.classSuspension),
        sample('advisory', category: NoticeCategory.advisory)]);

      // The original overlay assertion surfaced as the morph expanded.
      await t.tap(find.byType(FeedFilterMorph));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Filter announcements'), findsWidgets);
      expect(t.takeException(), isNull);

      // Verify selecting an option closes the filter with valid semantics.
      await t.tap(find.text('Class updates').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      expect(find.text('Notice suspension'), findsOneWidget);
      expect(t.takeException(), isNull);

      // Reopen and dismiss using the backdrop without changing the filter.
      await t.tap(find.byType(FeedFilterMorph));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      await t.tapAt(const Offset(8, 8));
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      expect(t.takeException(), isNull);
    } finally {
      // WidgetTester checks outstanding semantics handles BEFORE addTearDown.
      // Dispose synchronously inside the test, even if an expectation fails.
      semanticsHandle.dispose();
    }
  });

  testWidgets('offline cached and unavailable are distinct branded states', (t) async {
    await mount(t, [sample('cached').asCached()], phase: LoadPhase.offline);
    expect(find.text('Last known information'), findsOneWidget);
    expect(find.text('Notice cached'), findsOneWidget);
    await mount(t, null, phase: LoadPhase.error);
    expect(find.text('Announcements unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('empty state is not an error or a fake card', (t) async {
    await mount(t, [], phase: LoadPhase.empty);
    expect(find.text('No announcements yet'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(FeedNoticeCard), findsNothing);
  });
}
