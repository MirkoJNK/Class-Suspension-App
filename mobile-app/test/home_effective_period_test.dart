import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/features/home/home_ui_parts.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

DateTime philippineTime(int year, int month, int day, int hour, int minute) =>
    DateTime.utc(year, month, day, hour, minute)
        .subtract(const Duration(hours: 8));

Future<void> showHero(WidgetTester tester, HomeStatus status) async {
  await tester.pumpWidget(MaterialApp(theme: readyTheme(),
    home: Scaffold(body: SingleChildScrollView(child: StatusHero(
      status: status, phase: LoadPhase.ready, refreshing: false,
      hasDetails: true, onPrimary: () {}, onRefresh: () {},
      errorMessage: null,
    )))));
  await tester.pump();
}

void main() {
  test('partial and full status share exact-time display, not an inferred cutoff', () {
    final from = philippineTime(2026, 11, 22, 6, 0);
    final morningEnd = philippineTime(2026, 11, 22, 11, 59);
    final dayEnd = philippineTime(2026, 11, 22, 23, 59);
    final partial = HomeStatus(state: ClassState.partial,
      affectedScope: 'College face-to-face classes, morning only',
      effectiveStart: from, effectiveEnd: morningEnd);
    final full = HomeStatus(state: ClassState.suspended,
      affectedScope: 'All face-to-face classes, whole day',
      effectiveStart: from, effectiveEnd: dayEnd);
    expect(formatStatusEffectivePeriod(partial),
      'Effective from Nov 22, 6:00 AM until Nov 22, 11:59 AM');
    expect(formatStatusEffectivePeriod(full),
      'Effective from Nov 22, 6:00 AM until Nov 22, 11:59 PM');
  });

  test('start only, end only, and absent periods do not invent clock times', () {
    final start = philippineTime(2026, 11, 22, 6, 0);
    final end = philippineTime(2026, 11, 22, 11, 59);
    expect(formatStatusEffectivePeriod(HomeStatus(state: ClassState.partial,
      affectedScope: 'Morning only', effectiveStart: start)),
      'Effective from Nov 22, 6:00 AM');
    expect(formatStatusEffectivePeriod(HomeStatus(state: ClassState.partial,
      effectiveEnd: end)), 'Effective until Nov 22, 11:59 AM');
    expect(formatStatusEffectivePeriod(const HomeStatus(state: ClassState.partial)), isNull);
    expect(formatStatusEffectivePeriod(const HomeStatus(state: ClassState.partial,
      affectedScope: 'Morning only')), isNull);
  });

  test('timezone conversion preserves cross-midnight and cross-month ranges', () {
    final start = DateTime.parse('2026-11-22T23:30:00+08:00');
    final end = DateTime.parse('2026-11-23T01:30:00+08:00');
    expect(formatStatusEffectivePeriod(HomeStatus(state: ClassState.suspended,
      effectiveStart: start, effectiveEnd: end)),
      'Effective from Nov 22, 11:30 PM until Nov 23, 1:30 AM');
    expect(formatStatusEffectivePeriod(HomeStatus(state: ClassState.partial,
      effectiveStart: DateTime.parse('2026-11-30T23:30:00+08:00'),
      effectiveEnd: DateTime.parse('2026-12-01T01:30:00+08:00'))),
      'Effective from Nov 30, 11:30 PM until Dec 1, 1:30 AM');
  });

  test('official date-only wording is preserved verbatim without false midnight', () {
    const dateOnly = HomeStatus(state: ClassState.partial,
      effectivePeriodText: 'Effective on Nov 22, afternoon only');
    expect(formatStatusEffectivePeriod(dateOnly),
      'Effective on Nov 22, afternoon only');
    expect(formatStatusEffectivePeriod(const HomeStatus(state: ClassState.partial,
      effectivePeriodText: '  ')), isNull);
  });

  test('invalid legacy cached range degrades safely to confirmed start time', () {
    final status = HomeStatus(state: ClassState.partial,
      effectiveStart: philippineTime(2026, 11, 22, 11, 59),
      effectiveEnd: philippineTime(2026, 11, 22, 6, 0));
    expect(formatStatusEffectivePeriod(status),
      'Effective from Nov 22, 11:59 AM');
  });

  test('authorized JSON and cache preserve precise and coarse effective periods', () {
    final json = <String, dynamic>{
      'official': true, 'resolverApproved': true,
      'state': 'partial', 'issuer': 'Test issuing authority',
      'schoolId': 's1', 'campusId': 'c1', 'levelId': 'college',
      'checkedAt': '2026-11-22T05:30:00+08:00',
      'updatedAt': '2026-11-22T05:00:00+08:00',
      'affectedScope': 'Morning only',
      'effectiveStart': '2026-11-22T06:00:00+08:00',
      'effectiveEnd': '2026-11-22T11:59:00+08:00',
    };
    final result = HomeStatus.fromJson(json);
    expect(formatStatusEffectivePeriod(HomeStatus.fromCacheJson(result.toCacheJson())),
      'Effective from Nov 22, 6:00 AM until Nov 22, 11:59 AM');
    expect(() => HomeStatus.fromJson({...json,
      'effectiveEnd': '2026-11-22T05:59:00+08:00'}), throwsFormatException);
    expect(() => HomeStatus.fromJson({...json,
      'effectiveEnd': '2026-11-22T11:59:00'}), throwsFormatException);
    final coarse = HomeStatus.fromJson({...json,
      'effectiveStart': null, 'effectiveEnd': null,
      'effectivePeriodText': 'Effective Nov 22, morning only'});
    expect(formatStatusEffectivePeriod(HomeStatus.fromCacheJson(coarse.toCacheJson())),
      'Effective Nov 22, morning only');
  });

  testWidgets('partial hero exposes verified start and end without changing actions', (tester) async {
    await showHero(tester, HomeStatus(state: ClassState.partial,
      issuer: 'Campus office', checkedAt: philippineTime(2026, 11, 22, 5, 30),
      affectedScope: 'College face-to-face classes, morning only',
      effectiveStart: philippineTime(2026, 11, 22, 6, 0),
      effectiveEnd: philippineTime(2026, 11, 22, 11, 59)));
    expect(find.text('Effective from Nov 22, 6:00 AM until Nov 22, 11:59 AM'),
      findsOneWidget);
    expect(find.text('View details'), findsOneWidget);
    expect(find.byTooltip('Refresh class status'), findsOneWidget);
  });

  testWidgets('start-only partial hero omits until, with no placeholder', (tester) async {
    await showHero(tester, HomeStatus(state: ClassState.partial,
      affectedScope: 'College face-to-face classes, morning only',
      effectiveStart: philippineTime(2026, 11, 22, 6, 0)));
    expect(find.text('Effective from Nov 22, 6:00 AM'), findsOneWidget);
    expect(find.textContaining('until'), findsNothing);
  });
}
