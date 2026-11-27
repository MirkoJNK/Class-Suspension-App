import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ready_to_go/src/data/settings_store.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/settings/settings_controls.dart';
import 'package:ready_to_go/src/features/settings/settings_screen.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

class TestPrefs extends SharedPreferencesAsync {
  final Map<String, String> contents = {};
  @override
  Future<String?> getString(String key) async => contents[key];
  @override
  Future<void> setString(String key, String value) async { contents[key] = value; }
  @override
  Future<void> remove(String key) async { contents.remove(key); }
}

const profile = StudentProfile(
  schoolId: 'usc', schoolName: 'University of San Carlos',
  campusId: 'tc', campusName: 'Talamban Campus', city: 'Cebu City',
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested,
);

void main() {
  testWidgets('Settings displays migrated school and real switches', (tester) async {
    final store = SettingsStore(prefs: TestPrefs());
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: Scaffold(body: SettingsScreen(
        profile: profile, active: true, store: store,
        onActiveProfile: (_) async {}, onNoFollows: () async {}))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('My schools'), findsOneWidget);
    expect(find.text('University of San Carlos'), findsOneWidget);
    expect(find.text('Follow another school'), findsOneWidget);
    expect(find.byType(ReadySwitchVisual), findsNWidgets(3));
    expect(find.text('Always on'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
