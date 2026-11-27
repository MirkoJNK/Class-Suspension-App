import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Overlay-only visual. Both underlying mascots are hidden during this handoff;
/// the exact original source asset is rendered here without an independent
/// entrance/float controller. Rects come from live RenderBox geometry.
class SoftCloudHomeFlight extends StatelessWidget {
  const SoftCloudHomeFlight({
    super.key,
    required this.progress,
    required this.start,
    required this.destination,
    required this.reduceMotion,
  });
  final double progress;
  final Rect start;
  final Rect destination;
  final bool reduceMotion;

  static double _range(double p, double a, double b) =>
      ((p - a) / (b - a)).clamp(0.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) return const SizedBox.shrink();
    final anticipation = _range(progress, 0, .15);
    final traveling = Curves.easeInOutCubic.transform(_range(progress, .15, .93));
    final settling = Curves.easeOutCubic.transform(_range(progress, .93, 1));
    final center = Offset.lerp(start.center, destination.center, traveling)!;
    // Lift above the straight interpolation, keeping the movement upward.
    final lift = -54.0 * math.sin(math.pi * traveling);
    final width = start.width + (destination.width - start.width) * traveling;
    final height = width * (140 / 160);
    final anticipatorySquash = 1 - .046 * math.sin(math.pi * anticipation);
    final landingSquash = 1 - .024 * math.sin(math.pi * settling);
    final rect = Rect.fromCenter(center: center.translate(0, lift),
      width: width, height: height);
    // One complete original mascot is painted here. There are intentionally
    // no trail, particle or detached-face painters during the flight.
    return IgnorePointer(child: Stack(fit: StackFit.expand, children: [
      Positioned.fromRect(rect: rect, child: Transform.scale(
        scaleX: 1 + (1 - anticipatorySquash) * .6,
        scaleY: anticipatorySquash * landingSquash,
        child: SvgPicture.asset('assets/mascot/download.svg',
          fit: BoxFit.fill, excludeFromSemantics: true),
      )),
    ]));
  }
}
