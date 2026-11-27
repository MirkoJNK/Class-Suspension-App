import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/home_data_source.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/announcements/announcement_details_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

const profile = StudentProfile(schoolId: 'usc', schoolName: 'University of San Carlos',
  campusId: 'talamban', campusName: 'Talamban Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested);

HomeNotice notice({bool cached = false, bool retracted = false,
  bool all = false, String? startDate, String? text}) => HomeNotice(
  id: 'u1', title: 'Suspension of face-to-face classes across affected campuses',
  issuer: 'Campus office', issuerDescriptor: 'University announcement',
  publishedAt: DateTime.parse('2026-11-22T06:30:00+08:00'),
  message: text ?? 'Please read these official instructions.\n\nStay informed.',
  category: NoticeCategory.classSuspension,
  campusCoverage: all ? CampusCoverage.all : CampusCoverage.targeted,
  campusIds: all ? const [] : const ['talamban', 'south'],
  schoolIds: const ['usc'], levelIds: const ['college'],
  classMode: 'Face-to-face',
  effectiveStartDate: startDate, cached: cached, retracted: retracted);

Future<void> mount(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: child));
  await tester.pump();
}

void main() {
  testWidgets('full-screen editorial layout keeps sticky Back and no dock', (t) async {
    final longBody = List.generate(40, (i) => 'Official paragraph ${i + 1}.')
      .join('\n\n');
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      notice: notice(startDate: '2026-11-23', text: longBody)));
    expect(find.text('Announcement'), findsOneWidget);
    expect(find.text('Applies to'), findsOneWidget);
    expect(find.text('Effective date'), findsOneWidget);
    expect(find.text('November 23, 2026'), findsOneWidget);
    expect(find.textContaining('View original post'), findsNothing);
    expect(find.textContaining('View history'), findsNothing);
    expect(find.text('Feed'), findsNothing);
    await t.drag(find.byType(ListView).first, const Offset(0, -700));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Announcement'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('only own campus is summarized, original body is intact', (t) async {
    final original = 'Talamban and South campuses are affected.\n\nKeep this unchanged.';
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      notice: notice(text: original)));
    expect(find.text('Your campus'), findsOneWidget);
    expect(find.text('Talamban Campus'), findsOneWidget);
    expect(find.text('South'), findsNothing);
    expect(find.text(original), findsOneWidget);
    expect(find.text('Effective date'), findsNothing);
    expect(find.text('Class suspension'), findsOneWidget);
  });

  testWidgets('confirmed all-campus coverage displays All campuses', (t) async {
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      notice: notice(all: true)));
    expect(find.text('All campuses'), findsOneWidget);
    expect(find.text('Your campus'), findsNothing);
  });

  testWidgets('cached content is clearly last-known and remains readable', (t) async {
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      notice: notice(cached: true)));
    expect(find.textContaining('Last known information'), findsOneWidget);
    expect(find.textContaining('Stay informed.'), findsOneWidget);
  });

  testWidgets('retracted record never displays as a live article', (t) async {
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      notice: notice(retracted: true)));
    expect(find.text('Announcement unavailable'), findsOneWidget);
    expect(find.text('Applies to'), findsNothing);
    expect(find.textContaining('Stay informed.'), findsNothing);
  });

  testWidgets('loading uses quiet placeholders, then actual article', (t) async {
    final future = Completer<HomeNotice?>();
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      noticeId: 'u1', loadNotice: () => future.future));
    expect(find.text('Announcement'), findsOneWidget);
    expect(find.text('Applies to'), findsNothing);
    future.complete(notice());
    await t.pump();
    await t.pump();
    expect(find.text('Applies to'), findsOneWidget);
  });

  testWidgets('offline without cache shows branded recovery and retry', (t) async {
    var attempt = 0;
    Future<HomeNotice?> load() async {
      attempt++;
      if (attempt == 1) throw const HomeDataUnavailable('announcements');
      return notice();
    }
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      noticeId: 'u1', loadNotice: load));
    await t.pump();
    expect(find.text('You’re offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await t.pump();
    await t.pump();
    expect(find.text('Applies to'), findsOneWidget);
    expect(attempt, 2);
  });

  testWidgets('generic error stays within branded page and retains Back', (t) async {
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      noticeId: 'u1', loadNotice: () async => throw StateError('offline?')));
    await t.pump();
    expect(find.text('Announcement unavailable'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
  });

  testWidgets('wrong-campus content is not shown as applicable', (t) async {
    final otherCampus = HomeNotice(
      id: 'u1', title: 'For South only', issuer: 'Campus office',
      publishedAt: DateTime.utc(2026, 11, 22),
      message: 'This must never appear to Talamban.',
      campusIds: const ['south'], campusCoverage: CampusCoverage.targeted);
    await mount(t, AnnouncementDetailsScreen(
      profile: profile, notice: otherCampus));
    expect(find.text('Not for your campus'), findsOneWidget);
    expect(find.textContaining('must never appear'), findsNothing);
  });

  testWidgets('loader rejects mismatched ID and does not show its body', (t) async {
    final wrongId = HomeNotice(
      id: 'u2', title: 'Different notice', issuer: 'Campus office',
      publishedAt: DateTime.utc(2026, 11, 22),
      message: 'Wrong record payload',
      campusIds: const ['talamban'],
      campusCoverage: CampusCoverage.targeted);
    await mount(t, AnnouncementDetailsScreen(
      profile: profile, noticeId: 'u1', loadNotice: () async => wrongId));
    await t.pump();
    expect(find.text('Announcement unavailable'), findsOneWidget);
    expect(find.text('Wrong record payload'), findsNothing);
  });

  testWidgets('failed retry does not discard cached announcement', (t) async {
    await mount(t, AnnouncementDetailsScreen(profile: profile,
      notice: notice(cached: true),
      loadNotice: () async => throw const HomeDataUnavailable('announcements')));
    expect(find.textContaining('Last known information'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await t.pump();
    expect(find.textContaining('Last known information'), findsOneWidget);
    expect(find.textContaining('Stay informed.'), findsOneWidget);
  });

  testWidgets('Back returns to the originating route', (t) async {
    await mount(t, Builder(builder: (context) => Scaffold(
      body: Column(children: [
        const Text('Originating Feed screen'),
        ElevatedButton(onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) =>
            AnnouncementDetailsScreen(profile: profile, notice: notice()))),
          child: const Text('Open details')),
      ]))));
    await t.tap(find.text('Open details'));
    await t.pumpAndSettle();
    expect(find.text('Announcement'), findsOneWidget);
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await t.pumpAndSettle();
    expect(find.text('Originating Feed screen'), findsOneWidget);
    expect(find.text('Announcement'), findsNothing);
  });

  testWidgets('200% text at 320 width keeps meaningful content', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() async => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2)),
      child: MaterialApp(theme: readyTheme(), home: AnnouncementDetailsScreen(
        profile: profile, notice: notice(startDate: '2026-11-23')))));
    await t.pump();
    expect(find.text('Announcement'), findsOneWidget);
    expect(find.text('Applies to'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
