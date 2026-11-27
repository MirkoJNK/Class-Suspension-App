import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/profile_store.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_screen.dart';
import 'package:ready_to_go/src/services/onboarding_audio.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

class _AudioPreferenceStore extends ProfileStore {
  _AudioPreferenceStore({this.startMuted = false});
  final bool startMuted;
  bool? lastSavedMute;

  @override
  Future<bool> isAudioMuted() async => startMuted;

  @override
  Future<void> setAudioMuted(bool value) async { lastSavedMute = value; }

  @override
  Future<void> save(StudentProfile profile) async {}
}

/// Avoids native/web audio plugins while exercising the actual Welcome UI.
class _WelcomePlaybackSpy extends OnboardingAudio {
  final List<bool> welcomeAttempts = [];
  final List<String> otherStepEntries = [];
  Completer<bool>? delayedFirstAttempt;
  int stopCalls = 0;
  bool acceptAutomatic = false;
  bool throwAutomatic = false;

  @override
  Future<bool> playWelcome({bool fromUserGesture = false}) {
    welcomeAttempts.add(fromUserGesture);
    if (!fromUserGesture && delayedFirstAttempt != null) {
      return delayedFirstAttempt!.future;
    }
    if (!fromUserGesture && throwAutomatic) {
      return Future<bool>.error(StateError('Playback unavailable'));
    }
    // Mimics Chrome blocking automatic initial playback, while accepting a
    // subsequent tap initiated by the student.
    return Future<bool>.value(fromUserGesture || acceptAutomatic);
  }

  @override
  Future<void> onScreenEntered(String id) async { otherStepEntries.add(id); }

  @override
  Future<void> setMuted(bool value) async {}

  @override
  Future<void> continueSound() async {}

  @override
  Future<void> stop() async { stopCalls++; }

  @override
  Future<void> dispose() async {}
}

Widget _screen(_AudioPreferenceStore store, _WelcomePlaybackSpy audio) =>
    MaterialApp(
      theme: readyTheme(),
      home: OnboardingScreen(
        store: store,
        audio: audio,
        playIntro: false,
        onFinished: (_) {},
      ),
    );

void main() {
  testWidgets('blocked first Welcome narration stays silent and nonblocking',
      (tester) async {
    final audio = _WelcomePlaybackSpy();
    await tester.pumpWidget(_screen(_AudioPreferenceStore(), audio));
    await tester.pump();
    expect(audio.welcomeAttempts, [false]);
    expect(find.text('Hey there, ready to go?'), findsOneWidget);
    expect(find.text('Play welcome voice'), findsNothing);
    expect(find.byKey(const ValueKey('welcome-voice-retry')), findsNothing);
    expect(find.byTooltip('Mute onboarding voice'), findsOneWidget);
    expect(audio.welcomeAttempts, [false]);

    await tester.tap(find.text('Get started'));
    await tester.pump();
    expect(audio.otherStepEntries, contains('school'));
    expect(find.text('Play welcome voice'), findsNothing,
      reason: 'No retry control on any step.');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('success, rejection and exception keep identical Welcome layout',
      (tester) async {
    Rect? expectedDescription;
    Rect? expectedButton;
    for (final mode in [0, 1, 2]) {
      final audio = _WelcomePlaybackSpy()
        ..acceptAutomatic = mode == 0
        ..throwAutomatic = mode == 2;
      await tester.pumpWidget(_screen(_AudioPreferenceStore(), audio));
      await tester.pump();
      await tester.pump();
      final description = find.text(
        'Get class updates and suspension announcements for your school.');
      final button = find.text('Get started');
      expect(find.text('Play welcome voice'), findsNothing);
      expect(find.byKey(const ValueKey('welcome-voice-retry')), findsNothing);
      expect(audio.welcomeAttempts, [false]);
      expectedDescription ??= tester.getRect(description);
      expectedButton ??= tester.getRect(button);
      expect(tester.getRect(description), expectedDescription);
      expect(tester.getRect(button), expectedButton);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('persisted mute does not autoplay; unmuting is a valid gesture',
      (tester) async {
    final audio = _WelcomePlaybackSpy();
    final store = _AudioPreferenceStore(startMuted: true);
    await tester.pumpWidget(_screen(store, audio));
    await tester.pump();
    expect(audio.welcomeAttempts, isEmpty);
    expect(find.text('Play welcome voice'), findsNothing);

    await tester.tap(find.byTooltip('Turn voice on'));
    await tester.pump();
    expect(store.lastSavedMute, false);
    expect(audio.welcomeAttempts, [true],
      reason: 'Use the actual unmute tap without waiting for prefs I/O.');
    expect(find.text('Play welcome voice'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('late autoplay denial cannot show retry after leaving Welcome',
      (tester) async {
    final audio = _WelcomePlaybackSpy()
      ..delayedFirstAttempt = Completer<bool>();
    await tester.pumpWidget(_screen(_AudioPreferenceStore(), audio));
    await tester.pump();
    expect(audio.welcomeAttempts, [false]);
    await tester.tap(find.text('Get started'));
    await tester.pump();
    audio.delayedFirstAttempt!.complete(false);
    await tester.pump();
    expect(find.text('Play welcome voice'), findsNothing);
    expect(audio.otherStepEntries, contains('school'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('returning from login does not automatically replay Welcome',
      (tester) async {
    final audio = _WelcomePlaybackSpy();
    await tester.pumpWidget(_screen(_AudioPreferenceStore(), audio));
    await tester.pump();
    expect(audio.welcomeAttempts, [false]);
    await tester.tap(find.text('Already have an account? Log in'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(audio.stopCalls, 1);
    await tester.tap(find.byTooltip('Back'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Hey there, ready to go?'), findsOneWidget);
    expect(audio.welcomeAttempts, [false],
      reason: 'Auth navigation must not restart narration unprompted.');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
