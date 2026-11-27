import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/features/onboarding/soft_cloud_intro.dart';
import 'package:ready_to_go/src/services/onboarding_audio.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

void main() {
  test('left and right glances have intentional long holds', () {
    expect(SoftCloudIntroTiming.leftHoldMs, greaterThanOrEqualTo(400));
    expect(SoftCloudIntroTiming.rightHoldMs, greaterThanOrEqualTo(400));
    expect(SoftCloudIntroTiming.totalMs, greaterThan(2050));
    expect(SoftCloudIntroTiming.leftHoldEndMs,
      lessThan(SoftCloudIntroTiming.rightReachedMs));
    expect(SoftCloudIntroTiming.blinkEndMs,
      lessThan(SoftCloudIntroTiming.revealBeginMs));
  });

  testWidgets('intro holds both glances and emits three cues exactly once',
      (tester) async {
    final target = GlobalKey();
    final cues = <SoftCloudCue>[];
    var finished = 0;
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home:
      Scaffold(body: Stack(children: [
        Center(child: SizedBox(key: target, width: 200, height: 175)),
        Positioned.fill(child: SoftCloudIntro(
          welcomeMascotKey: target,
          onComplete: () => finished++,
          onCue: cues.add,
        )),
      ]))));
    await tester.pump();
    expect(find.text('Tap to say hello'), findsOneWidget);
    await tester.tap(find.text('Tap to say hello'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 175));
    expect(cues, [SoftCloudCue.introPopLeft]);
    // Still lingering at LEFT; the right-hand pop must not happen yet.
    await tester.pump(const Duration(milliseconds: 660));
    expect(cues, [SoftCloudCue.introPopLeft]);
    await tester.pump(const Duration(milliseconds: 50));
    expect(cues, [SoftCloudCue.introPopLeft, SoftCloudCue.introPopRight]);
    // Still holding RIGHT, not revealing too early.
    await tester.pump(const Duration(milliseconds: 750));
    expect(cues.length, 2);
    await tester.pump(const Duration(milliseconds: 600));
    expect(cues, [SoftCloudCue.introPopLeft,
      SoftCloudCue.introPopRight, SoftCloudCue.introReveal]);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(finished, 1);
    expect(cues.length, 3);
  });

  testWidgets('reduced motion goes straight to Welcome, with no SFX',
      (tester) async {
    final target = GlobalKey();
    final cues = <SoftCloudCue>[];
    var finished = 0;
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home:
      MediaQuery(data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: Stack(children: [
          Center(child: SizedBox(key: target, width: 200, height: 175)),
          Positioned.fill(child: SoftCloudIntro(
            welcomeMascotKey: target,
            onComplete: () => finished++,
            onCue: cues.add,
          )),
        ])))));
    await tester.pump();
    expect(finished, 0);
    await tester.tap(find.text('Tap to say hello'));
    await tester.pump();
    expect(finished, 1);
    expect(cues, isEmpty);
  });
}
