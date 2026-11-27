import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/config/preview_mode.dart';
import 'package:ready_to_go/src/data/settings_store.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/domain/settings_models.dart';
import 'package:ready_to_go/src/features/home/home_screen.dart';
import 'package:ready_to_go/src/features/home/home_ui_parts.dart';
import 'package:ready_to_go/src/features/developer/compact_preview_page.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';
import 'multi_follow_priority_v124_test.dart' show profile;

class _MemoryStore extends SettingsStore {
  _MemoryStore(this.value);
  SettingsSnapshot? value;
  @override Future<SettingsSnapshot?> load() async => value;
  @override Future<void> save(SettingsSnapshot snapshot) async { value = snapshot; }
  @override Future<void> clear() async { value = null; }
}

Future<void> frames(WidgetTester tester) async {
  for (int i=0; i<8; i++) { await tester.pump(const Duration(milliseconds: 150)); }
}

void main() {
  // Run explicitly: flutter test --dart-define=READY_TO_GO_PREVIEW_SCHOOLS=true
  // test/developer_preview_widget_test.dart
  testWidgets('saved USC College and high-school JHS can swipe during JHS and Basic Education fixtures',
      (tester) async {
    final usc = profile('usc-preview', 'usc-talamban', EducationLevel.college);
    final high = profile('preview-ccnshs', 'preview-ccnshs-main', EducationLevel.juniorHigh);
    final saved = [usc, high].map(FollowedCampus.fromProfile).toList();
    final initial=SettingsSnapshot(follows: saved, activeId: saved.first.id,
        preferences: const SettingsPreferences());
    final store = _MemoryStore(initial);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: HomeScreen(
      profile: usc, settingsStore: store, onRestartPreview: () async {})));
    await frames(tester);
    HomeStatus? current()=>tester.widget<StatusHero>(find.byType(StatusHero)).status;
    Future<void> openApp() async {
      await tester.tap(find.text('Settings').last);
      await frames(tester);
      final app = find.text('App scenarios');
      await tester.ensureVisible(app);
      await tester.tap(app);
      await frames(tester);
      expect(find.byType(CompactAppPreviewPage), findsOneWidget);
      expect(find.text('Class status'), findsNothing);
      expect(find.text('Compare student profiles'), findsNothing);
      expect(find.text('Suspension & targeting'), findsOneWidget);
      await tester.tap(find.text('Suspension & targeting'));
      await frames(tester);
    }
    Future<void> applyLevel(String label) async {
      final level=find.byKey(const ValueKey('preview-field-Education level'));
      await tester.ensureVisible(level);
      await tester.tap(level);
      await frames(tester);
      await tester.tap(find.text(label).last);
      await frames(tester);
      final apply=find.text('Apply scenario');
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await frames(tester);
      expect(find.byType(CompactAppPreviewPage), findsNothing);
      expect(current()?.schoolId, high.schoolId);
      expect(current()?.state, ClassState.suspended);
      expect(find.text('1 of 2'), findsOneWidget);
    }
    await openApp();
    await applyLevel('Junior High School');
    final noticeId=current()?.announcementId;
    expect(noticeId, isNotNull);
    await tester.drag(find.byType(StatusHero), const Offset(-280, 0));
    await frames(tester);
    expect(current()?.schoolId, usc.schoolId);
    expect(current()?.state, ClassState.ongoing);
    expect(current()?.announcementId, isNull);
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.text('View details'), findsNothing);
    await tester.tap(find.byTooltip('Refresh class status'));
    await frames(tester);
    expect(current()?.schoolId, usc.schoolId);
    await tester.tap(find.text('Feed').last);
    await frames(tester);
    await tester.tap(find.text('Weather').last);
    await frames(tester);
    await tester.tap(find.text('Home').last);
    await frames(tester);
    expect(current()?.schoolId, usc.schoolId);
    await tester.drag(find.byType(StatusHero), const Offset(280, 0));
    await frames(tester);
    expect(current()?.schoolId, high.schoolId);
    expect(current()?.announcementId, noticeId);
    expect(find.text('1 of 2'), findsOneWidget);
    await openApp();
    await applyLevel('Basic Education');
    await tester.drag(find.byType(StatusHero), const Offset(-280, 0));
    await frames(tester);
    expect(current()?.schoolId, usc.schoolId);
    expect(current()?.state, ClassState.ongoing);
    expect(store.value?.follows.map((f)=>f.id).toList(), saved.map((f)=>f.id).toList());
    expect(store.value?.activeId, saved.first.id);
    await tester.tap(find.text('Settings').last);
    await frames(tester);
    await tester.ensureVisible(find.text('Reset preview'));
    await tester.tap(find.text('Reset preview'));
    await frames(tester);
    expect(store.value?.activeId, saved.first.id);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !previewSchoolsEnabled || configuredDirectoryApiBaseUrl.trim().isNotEmpty);
}
