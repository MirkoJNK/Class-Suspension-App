import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/profile_store.dart';
import 'package:ready_to_go/src/data/school_directory.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_screen.dart';
import 'package:ready_to_go/src/widgets/soft_cloud.dart';

class _FakeDirectory extends SchoolDirectory {
  @override
  Future<List<School>> load() async => const [
    School(id: 'test-school', name: 'Test University', campuses: [
      Campus(
        id: 'test-campus', name: 'Talamban Campus', city: 'Cebu City',
        levels: [EducationLevel.college],
      ),
    ]),
  ];
}

class _MemoryStore extends ProfileStore {
  @override
  Future<bool> isAudioMuted() async => true;

  @override
  Future<void> setAudioMuted(bool muted) async {}

  @override
  Future<void> save(StudentProfile profile) async {}
}

void main() {
  testWidgets('flight masks every completion mascot painter but retains its measured box',
      (tester) async {
    final hideSource = ValueNotifier<bool>(false);
    final geometryKey = GlobalKey(debugLabel: 'completionBounds');

    await tester.pumpWidget(MaterialApp(home: OnboardingScreen(
      store: _MemoryStore(),
      directory: _FakeDirectory(),
      playIntro: false,
      hideCompletionMascot: hideSource,
      completionCloudKey: geometryKey,
      onFinished: (_) {},
    )));
    await tester.pump();

    await tester.tap(find.text('Get started'));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
    await tester.tap(find.text('Test University'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.text('Talamban Campus'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.text('College'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();

    expect(find.text("You're all set!"), findsOneWidget);
    expect(find.byType(SoftCloud), findsOneWidget);
    expect(geometryKey.currentContext, isNotNull);
    final targetRectBefore = tester.getRect(find.byKey(geometryKey));

    // Root-flight notifier overrides any cached AnimatedBuilder child config.
    // Crucially, the source SoftCloud is REMOVED rather than faded to zero.
    hideSource.value = true;
    await tester.pump();
    expect(find.byType(SoftCloud), findsNothing);
    expect(geometryKey.currentContext, isNotNull);
    expect(tester.getRect(find.byKey(geometryKey)), targetRectBefore);

    hideSource.value = false;
    await tester.pump();
    expect(find.byType(SoftCloud), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    hideSource.dispose();
  });
}
