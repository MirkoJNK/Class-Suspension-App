import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/features/home/home_ui_parts.dart';
import 'package:ready_to_go/src/features/home/home_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

void main() {
  testWidgets('no linked notice uses See updates and has a Refresh action', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: Scaffold(body: SingleChildScrollView(child: StatusHero(
        status: const HomeStatus(state: ClassState.waiting),
        phase: LoadPhase.ready, refreshing: false,
        hasDetails: false, onPrimary: () {}, onRefresh: () {},
        errorMessage: null)))));
    await tester.pump();
    expect(find.text('See updates'), findsOneWidget);
    expect(find.byTooltip('Refresh class status'), findsOneWidget);
  });

  testWidgets('no development descriptions or weather warning copy appear in Home components',
      (tester) async {
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: Scaffold(
      body: SingleChildScrollView(child: Column(children: [
        StatusHero(status: HomeStatus(state: ClassState.ongoing,
          basis: 'Successful preview status check'), phase: LoadPhase.ready,
          refreshing: false, hasDetails: false, onPrimary: () {},
          onRefresh: () {}, errorMessage: null),
        WeatherCard(weather: null, phase: LoadPhase.error,
          location: 'Cebu City', onForecast: () {}, onRetry: () {}),
      ])))));
    await tester.pump();
    expect(find.textContaining('Successful preview status check'), findsNothing);
    expect(find.textContaining('Weather does not determine'), findsNothing);
  });

  testWidgets('weather footer shows Forecast but no provider or update time', (tester) async {
    final weather = HomeWeather(
      condition: WeatherCondition.storm,
      description: 'Thunderstorm', celsius: 28, city: 'Cebu City',
      provider: 'TEST_PROVIDER_NOT_FOR_DISPLAY',
      updatedAt: DateTime.utc(2026, 11, 22, 1, 34),
    );
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: Scaffold(
      body: SingleChildScrollView(child: WeatherCard(
        weather: weather, phase: LoadPhase.ready, location: 'Cebu City',
        onForecast: () {}, onRetry: () {},
      )))));
    await tester.pump();
    expect(find.text('Forecast'), findsOneWidget);
    expect(find.text('Weather in Cebu City'), findsOneWidget);
    expect(find.textContaining('TEST_PROVIDER_NOT_FOR_DISPLAY'), findsNothing);
    expect(find.textContaining('1:34 AM'), findsNothing);
  });

  testWidgets('hero metadata stays present after high-contrast styling', (tester) async {
    final status = HomeStatus(state: ClassState.suspended,
      issuer: 'Campus office', checkedAt: DateTime.utc(2026, 11, 22, 1, 34),
      affectedScope: 'All face-to-face classes',
      effectiveStart: DateTime.utc(2026, 11, 22, 6));
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: Scaffold(
      body: SingleChildScrollView(child: StatusHero(status: status,
        phase: LoadPhase.ready, refreshing: false, hasDetails: true,
        onPrimary: () {}, onRefresh: () {}, errorMessage: null,
      )))));
    await tester.pump();
    expect(find.textContaining('Source: Campus office'), findsOneWidget);
    expect(find.textContaining('Last checked:'), findsOneWidget);
    expect(find.textContaining('Effective from'), findsOneWidget);
  });

  testWidgets('linked notice uses View details', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: Scaffold(body: SingleChildScrollView(child: StatusHero(
        status: const HomeStatus(state: ClassState.partial,
          affectedScope: 'Morning classes only'),
        phase: LoadPhase.ready, refreshing: false,
        hasDetails: true, onPrimary: () {}, onRefresh: () {},
        errorMessage: null)))));
    await tester.pump();
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Morning classes only'), findsOneWidget);
  });

  testWidgets('announcement detail excludes debug banners', (tester) async {
    final notice = HomeNotice(id: 'notice-1', title: 'Campus schedule advisory',
      issuer: 'Campus office', publishedAt: DateTime.utc(2026, 11, 22, 1),
      message: 'Please review the announcement.');
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: AnnouncementDetailBridge(notice: notice)));
    await tester.pump();
    expect(find.text('Campus schedule advisory'), findsOneWidget);
    expect(find.textContaining('DEVELOPER PREVIEW'), findsNothing);
    expect(find.textContaining('PREVIEW ONLY'), findsNothing);
  });

}
