import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/main.dart';
import 'package:ready_to_go/src/data/profile_store.dart';
import 'package:ready_to_go/src/data/school_directory.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_finish_flight.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_screen.dart';
import 'package:ready_to_go/src/services/onboarding_audio.dart';

class _MemoryProfileStore extends ProfileStore {
  StudentProfile? saved;

  @override
  Future<StudentProfile?> load() async => saved;
  @override
  Future<void> save(StudentProfile profile) async { saved = profile; }
  @override
  Future<bool> isAudioMuted() async => true;
  @override
  Future<void> setAudioMuted(bool value) async {}
}

class _LocalSchoolDirectory extends SchoolDirectory {
  @override
  Future<List<School>> load() async => const [
    School(id: 'school-a', name: 'Test University', campuses: [
      Campus(id: 'campus-a', name: 'Talamban Campus', city: 'Cebu City',
          levels: [EducationLevel.college]),
    ]),
  ];
}

/// Never uses a platform audio player in this widget test.
class _SilentAudioSpy extends OnboardingAudio {
  int homeSoundBarriers = 0;
  int effectsAfterBarrier = 0;
  bool barrierActive = false;

  @override
  Future<void> setMuted(bool value) async {}
  @override
  Future<void> onScreenEntered(String id) async {}
  @override
  Future<void> finishIntroEffects() async {}
  @override
  Future<void> playCue(SoftCloudCue cue) async {
    if (barrierActive) effectsAfterBarrier++;
  }
  @override
  Future<void> continueSound() async {
    if (barrierActive) effectsAfterBarrier++;
  }
  @override
  Future<void> endForHome() async {
    barrierActive = true;
    homeSoundBarriers++;
  }
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('Let\'s go! unmounts outgoing face scene during silent shared flight',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _MemoryProfileStore();
    final audio = _SilentAudioSpy();
    await tester.pumpWidget(ReadyToGoApp(
      store: store,
      directory: _LocalSchoolDirectory(),
      audio: audio,
    ));
    await tester.pump();
    await tester.tap(find.text('Tap to say hello'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3400));
    await tester.pump();
    expect(find.text('Get started'), findsOneWidget);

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
    expect(store.saved, isNotNull);

    await tester.tap(find.text("Let's go!"));
    await tester.pump();
    await tester.pump();
    expect(audio.homeSoundBarriers, 1);
    expect(find.byType(OnboardingScreen), findsNothing,
        reason: 'No source scene may remain to draw an orphaned face.');
    expect(find.byType(SoftCloudHomeFlight), findsOneWidget,
        reason: 'Only the original SVG traveler owns the visible mascot.');
    expect(audio.effectsAfterBarrier, 0);

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SoftCloudHomeFlight), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SoftCloudHomeFlight), findsNothing);
    expect(audio.effectsAfterBarrier, 0);
    expect(audio.homeSoundBarriers, 1);
    expect(store.saved, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
