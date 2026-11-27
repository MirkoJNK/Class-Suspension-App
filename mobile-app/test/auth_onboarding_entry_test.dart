import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/profile_store.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_screen.dart';
import 'package:ready_to_go/src/services/auth_repository.dart';
import 'package:ready_to_go/src/services/onboarding_audio.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

class _QuietStore extends ProfileStore {
  @override
  Future<bool> isAudioMuted() async => true;
  @override
  Future<void> setAudioMuted(bool muted) async {}
  @override
  Future<void> save(StudentProfile profile) async {}
}

class _AudioSpy extends OnboardingAudio {
  int stopCalls = 0;
  final List<String> entries = [];
  @override
  Future<void> onScreenEntered(String id) async { entries.add(id); }
  @override
  Future<void> stop() async { stopCalls++; }
  @override
  Future<void> setMuted(bool muted) async {}
}

void main() {
  testWidgets('Welcome login and Back preserve onboarding and stop audio',
      (tester) async {
    final audio = _AudioSpy();
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: OnboardingScreen(
      store: _QuietStore(), audio: audio, playIntro: false,
      authRepository: const UnavailableStudentAuthRepository(),
      onFinished: (_) {},
    )));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Hey there, ready to go?'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    final enteredBefore = audio.entries.length;
    await tester.tap(find.text('Already have an account? Log in'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(audio.stopCalls, 1);
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Hey there, ready to go?'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(audio.entries.length, enteredBefore,
      reason: 'Returning from login must not replay the intro or narration');
    await tester.pumpWidget(const SizedBox.shrink());
    await audio.dispose();
  });
}
