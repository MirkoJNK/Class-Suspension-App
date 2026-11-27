import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:ready_to_go/src/features/onboarding/onboarding_finish_flight.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

void main() {
  testWidgets('flight begins at actual source and reaches measured destination',
      (tester) async {
    const source = Rect.fromLTWH(28, 260, 220, 192.5);
    const target = Rect.fromLTWH(270, 52, 84, 73.5);
    Future<void> render(double p) => tester.pumpWidget(MaterialApp(
      theme: readyTheme(), home: Scaffold(body: SizedBox.expand(
        child: SoftCloudHomeFlight(progress: p,
          start: source, destination: target, reduceMotion: false),
      )),
    ));
    await render(0);
    expect(find.byType(SvgPicture), findsOneWidget);
    final original = tester.getRect(find.byType(SvgPicture));
    expect(original.center.dx, closeTo(source.center.dx, 1));
    expect(original.center.dy, closeTo(source.center.dy, 1));
    await render(.5);
    expect(find.byType(SvgPicture), findsOneWidget);
    await render(1);
    expect(find.byType(SvgPicture), findsOneWidget);
    final landed = tester.getRect(find.byType(SvgPicture));
    expect(landed.center.dx, closeTo(target.center.dx, 1));
    expect(landed.center.dy, closeTo(target.center.dy, 1));
  });

  testWidgets('flight respects reduced motion', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      SoftCloudHomeFlight(progress: .5,
        start: const Rect.fromLTWH(0, 200, 200, 175),
        destination: const Rect.fromLTWH(260, 30, 84, 73.5),
        reduceMotion: true))));
    expect(find.byType(SvgPicture), findsNothing);
  });
}
