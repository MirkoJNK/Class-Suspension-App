import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/profile_store.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_screen.dart';
import 'package:ready_to_go/src/features/onboarding/soft_cloud_intro.dart';
import 'package:ready_to_go/src/services/onboarding_audio.dart';

class _Store extends ProfileStore {
  _Store(this.preference);
  final Future<bool> preference;
  @override
  Future<bool> isAudioMuted() => preference;
}

class _AudioSpy extends OnboardingAudio {
  final cues = <SoftCloudCue>[];
  int welcomes = 0;
  int retries = 0;
  bool blocked = false;
  @override
  void prepareGreeting() {}
  @override
  Future<void> setMuted(bool value) async {}
  @override
  Future<void> playCue(SoftCloudCue cue) async { cues.add(cue); }
  @override
  Future<void> primeCueFromGesture(SoftCloudCue cue) async { cues.add(cue); }
  @override
  Future<void> finishIntroEffects() async {}
  @override
  Future<bool> playWelcome({bool fromUserGesture = false}) async {
    welcomes++;
    if (fromUserGesture) retries++;
    return !blocked || fromUserGesture;
  }
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

Widget _screen(_Store store, _AudioSpy audio) => MaterialApp(home:
  OnboardingScreen(store: store, audio: audio, playIntro: true,
    onFinished: (_) {}));

void main() {
  testWidgets('waiting stays still except eyes; one tap starts one reveal', (tester) async {
    final audio = _AudioSpy()..blocked = true;
    await tester.pumpWidget(_screen(_Store(Future.value(false)), audio));
    await tester.pump();
    final label = find.text('Tap to say hello');
    expect(label, findsOneWidget);
    expect(find.text('Tap to begin'), findsNothing);
    final position = tester.getRect(label);
    final style = tester.widget<Text>(label).style;
    for (final elapsed in [5500, 200, 5500, 200]) {
      await tester.pump(Duration(milliseconds: elapsed));
      expect(tester.getRect(label), position);
      expect(tester.widget<Text>(label).style, style);
      expect(audio.cues, isEmpty);
      expect(audio.welcomes, 0);
    }
    final hit = tester.getRect(find.byKey(const ValueKey('soft-cloud-greeting')));
    final eyes = Offset(hit.center.dx, hit.top + 36);
    await tester.tapAt(eyes);
    await tester.tapAt(eyes);
    await tester.pump();
    expect(label, findsNothing);
    for (final elapsed in [175, 710, 1400, 1000]) {
      await tester.pump(Duration(milliseconds: elapsed));
    }
    await tester.pump();
    expect(find.byType(SoftCloudIntro), findsNothing);
    expect(audio.cues, SoftCloudCue.values);
    expect(audio.welcomes, 1);
    expect(audio.retries, 0);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('Play welcome voice'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('muted and not-yet-loaded preference both permit silent entry', (tester) async {
    for (final early in [false, true]) {
      final audio = _AudioSpy();
      final preference = Completer<bool>();
      if (!early) preference.complete(true);
      await tester.pumpWidget(_screen(_Store(preference.future), audio));
      await tester.pump();
      await tester.tap(find.text('Tap to say hello'));
      await tester.pump();
      if (early) preference.complete(true);
      await tester.pump(const Duration(milliseconds: 3300));
      await tester.pump();
      expect(find.byType(SoftCloudIntro), findsNothing);
      expect(audio.cues, isEmpty);
      expect(audio.welcomes, 0);
      expect(find.text('Play welcome voice'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('greeting activates from every viewport edge and empty background', (tester) async {
    for (final fraction in [const Offset(.02, .02), const Offset(.98, .02),
      const Offset(.02, .98), const Offset(.98, .98), const Offset(.5, .85), const Offset(.5, .5)]) {
      final target = GlobalKey();
      int count = 0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [
        Center(child: SizedBox(key: target, width: 200, height: 175)),
        Positioned.fill(child: SoftCloudIntro(welcomeMascotKey: target,
          onGreeting: () => count++, onComplete: () {}, onCue: (_) {})),
      ]))));
      await tester.pump();
      final rect = tester.getRect(find.byKey(const ValueKey('soft-cloud-greeting')));
      final point = rect.topLeft + Offset(rect.width * fraction.dx, rect.height * fraction.dy);
      await tester.tapAt(point);
      await tester.tapAt(point);
      await tester.pump();
      expect(count, 1);
      expect(find.text('Tap to say hello'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('greeting can be activated from keyboard', (tester) async {
    final target = GlobalKey();
    int activations = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [
      Center(child: SizedBox(key: target, width: 200, height: 175)),
      Positioned.fill(child: SoftCloudIntro(welcomeMascotKey: target,
        onGreeting: () => activations++, onComplete: () {}, onCue: (_) {})),
    ]))));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activations, 1);
    expect(find.text('Tap to say hello'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
