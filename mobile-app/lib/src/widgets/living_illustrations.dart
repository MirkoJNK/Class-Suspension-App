import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../domain/home_models.dart';

const _artRoot = 'assets/illustrations/';

bool readyReduceMotion(BuildContext context) {
  final media = MediaQuery.maybeOf(context);
  return (media?.disableAnimations ?? false) || (media?.accessibleNavigation ?? false);
}

Widget _vector(String filename, {double? width, double? height}) =>
  SvgPicture.asset('$_artRoot$filename', width: width, height: height,
    fit: BoxFit.contain, excludeFromSemantics: true);

/// Source files are individually editable original SVG layers. Nothing is a
/// raster/GIF/Lottie stand-in. Each layer has its own motion clock to prevent
/// mechanically synchronized looping.
class LivingSchoolScene extends StatefulWidget {
  const LivingSchoolScene({super.key, required this.state, this.size = 144,
    this.emergency = false});
  final ClassState state;
  final double size;
  final bool emergency;

  @override
  State<LivingSchoolScene> createState() => _LivingSchoolSceneState();
}

class _LivingSchoolSceneState extends State<LivingSchoolScene> with TickerProviderStateMixin {
  late final AnimationController sway;
  late final AnimationController drift;
  late final AnimationController atmosphere;
  late final AnimationController rainfall;
  late final AnimationController entrance;

  @override
  void initState() {
    super.initState();
    sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 3900))..repeat(reverse: true);
    drift = AnimationController(vsync: this, duration: const Duration(milliseconds: 6100))..repeat(reverse: true);
    atmosphere = AnimationController(vsync: this, duration: const Duration(milliseconds: 4700))..repeat(reverse: true);
    rainfall = AnimationController(vsync: this, duration: const Duration(milliseconds: 1320))..repeat();
    entrance = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) entrance.forward();
    });
  }

  @override
  void dispose() {
    sway.dispose(); drift.dispose(); atmosphere.dispose(); rainfall.dispose(); entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    final w = widget.size;
    return Semantics(
      image: true, label: widget.emergency ? 'Animated illustrated campus safety scene'
        : 'Living illustrated school scene',
      child: SizedBox(width: w, height: w * .875,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([sway, drift, atmosphere, rainfall, entrance]),
            builder: (context, _) {
              final timeSway = reduced ? .5 : Curves.easeInOutSine.transform(sway.value);
              final timeDrift = reduced ? .5 : Curves.easeInOutSine.transform(drift.value);
              final timeAmbient = reduced ? .5 : Curves.easeInOutSine.transform(atmosphere.value);
              final enter = reduced ? 1.0 : Curves.easeOutBack.transform(entrance.value).clamp(0.0, 1.1);
              final isSuspended = widget.state == ClassState.suspended;
              final isPartial = widget.state == ClassState.partial;
              final isWaiting = widget.state == ClassState.waiting;
              final isUnknown = widget.state == ClassState.unavailable;
              final rainy = !widget.emergency && (isSuspended || isPartial);
              final showSun = !widget.emergency && widget.state == ClassState.ongoing;
              final showCalmCloud = !widget.emergency && (isWaiting || isUnknown);

              return Transform.translate(
                offset: Offset(0, reduced ? 0 : (1 - enter) * 10),
                child: Opacity(opacity: reduced ? 1 : entrance.value.clamp(0.0, 1.0),
                  child: Stack(clipBehavior: Clip.none, children: [
                    if (showCalmCloud) Positioned.fill(child: Transform.translate(
                      offset: Offset((timeDrift - .5) * 4, (timeAmbient - .5) * 2),
                      child: _vector('school_cloud.svg'))),
                    if (showSun) Positioned.fill(child: Transform.translate(
                      offset: Offset((timeDrift - .5) * 2, (timeAmbient - .5) * 2),
                      child: _vector('school_sun.svg'))),
                    Positioned.fill(child: Transform.translate(
                      offset: Offset(0, reduced ? 0 : (timeAmbient - .5) * 1.4),
                      child: _vector('school_base.svg'))),
                    Positioned.fill(child: Transform.rotate(
                      // Root the sway at the base of the actual visible trunk.
                      alignment: const Alignment(-.69, .72),
                      angle: reduced ? 0 : (timeSway - .5) * (rainy ? .19 : .075),
                      child: _vector('school_tree.svg'))),
                    if (rainy) ...[
                      // The cloud and its rain emission share the same drift.
                      // Suspended and partial now use identical school geometry.
                      Positioned.fill(child: Transform.translate(
                        offset: Offset((timeDrift - .5) * 3, (timeAmbient - .5) * 2),
                        child: CustomPaint(painter: _SchoolRainPainter(
                          progress: reduced ? 0 : rainfall.value,
                          still: reduced, heavy: false)))),
                      Positioned.fill(child: Transform.translate(
                        offset: Offset((timeDrift - .5) * 3, (timeAmbient - .5) * 2),
                        child: _vector('school_rain_cloud.svg'))),
                    ],
                    if (isUnknown) Positioned.fill(child: Transform.translate(
                      offset: Offset((timeDrift - .5) * 2, 0),
                      child: _vector('school_signal.svg'))),
                    if (widget.emergency) Positioned.fill(child: Transform.translate(
                      offset: Offset(0, (timeAmbient - .5) * 2),
                      child: _vector('school_alert.svg'))),
                  ]),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Rain emerges directly below the illustrated cloud, not from above the roof.
/// Coordinates are normalized to the same 160 x 140 SVG illustration space.
class _SchoolRainPainter extends CustomPainter {
  const _SchoolRainPainter({required this.progress, required this.still, required this.heavy});
  final double progress;
  final bool still;
  final bool heavy;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF2359BC)
      ..strokeWidth = size.width * .022..strokeCap = StrokeCap.round;
    for (var i = 0; i < (heavy ? 5 : 4); i++) {
      final x = size.width * (.515 + i * .063);
      final phase = still ? .45 : (progress + .18 * i) % 1;
      final y = size.height * (.325 + phase * .19);
      canvas.drawLine(Offset(x, y), Offset(x - size.width * .023,
        y + size.height * .07), paint);
    }
  }
  @override
  bool shouldRepaint(covariant _SchoolRainPainter other) =>
    progress != other.progress || still != other.still || heavy != other.heavy;
}

class LivingWeatherScene extends StatefulWidget {
  const LivingWeatherScene({super.key, required this.condition, this.size = 112, this.night = false});
  final WeatherCondition condition;
  final double size;
  /// Layer the moon behind the foreground cloud for rainy/cloudy nights.
  final bool night;

  @override
  State<LivingWeatherScene> createState() => _LivingWeatherSceneState();
}

class _LivingWeatherSceneState extends State<LivingWeatherScene> with TickerProviderStateMixin {
  late final AnimationController float;
  late final AnimationController rays;
  late final AnimationController rain;
  late final AnimationController wind;
  late final AnimationController lightning;

  @override
  void initState() {
    super.initState();
    float = AnimationController(vsync: this, duration: const Duration(milliseconds: 4100))..repeat(reverse: true);
    rays = AnimationController(vsync: this, duration: const Duration(milliseconds: 6100))..repeat(reverse: true);
    rain = AnimationController(vsync: this, duration: const Duration(milliseconds: 1250))..repeat();
    wind = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))..repeat(reverse: true);
    // An independently timed 7-second strike cycle: right, left, then rest.
    // Rain and cloud motion never pause while the lightning is hidden.
    lightning = AnimationController(vsync: this, duration: const Duration(milliseconds: 7000))..repeat();
  }

  @override
  void dispose() {
    float.dispose(); rays.dispose(); rain.dispose(); wind.dispose(); lightning.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = readyReduceMotion(context);
    final condition = widget.condition;
    return Semantics(image: true, label: '${condition.name} illustrated weather',
      child: SizedBox(width: widget.size, height: widget.size * .875,
        child: RepaintBoundary(child: AnimatedBuilder(
          animation: Listenable.merge([float, rays, rain, wind, lightning]),
          builder: (context, _) {
            final f = reduce ? .5 : Curves.easeInOutSine.transform(float.value);
            final r = reduce ? .5 : Curves.easeInOutSine.transform(rays.value);
            final w = reduce ? .5 : Curves.easeInOutSine.transform(wind.value);
            final rainy = condition == WeatherCondition.rainy || condition == WeatherCondition.heavyRain || condition == WeatherCondition.storm;
            final storm = condition == WeatherCondition.storm;
            final sun = !widget.night && (condition == WeatherCondition.sunny || condition == WeatherCondition.partlyCloudy);
            final cloudy = condition == WeatherCondition.partlyCloudy || condition == WeatherCondition.cloudy || rainy || condition == WeatherCondition.unknown;
            final night = widget.night || condition == WeatherCondition.nightClear;
            final windy = condition == WeatherCondition.windy;
            // The two bolts are invisible outside their brief individual
            // windows. In reduced motion, show a still right bolt instead.
            final rightStrike = reduce ? 1.0 : _strikeVisibility(lightning.value, .10, .24);
            final leftStrike = reduce ? 0.0 : _strikeVisibility(lightning.value, .40, .51);
            final rightReveal = reduce ? 1.0 : _strikeReveal(lightning.value, .10, .24);
            final leftReveal = reduce ? 0.0 : _strikeReveal(lightning.value, .40, .51);
            final cloudOffset = Offset((w - .5) * 5, (f - .5) * 4);
            return Stack(clipBehavior: Clip.none, children: [
              if (sun) Positioned.fill(child: Transform.rotate(
                angle: reduce ? 0 : (r - .5) * .085,
                child: Transform.scale(
                  scale: condition == WeatherCondition.sunny ? .98 + .012 * r : .80 + .02 * r,
                  child: _vector('weather_sun.svg')))),
              if (night) Positioned.fill(child: Transform.translate(
                offset: Offset(0, (f - .5) * 3), child: _vector('weather_moon.svg'))),
              // Paint the smaller rear cloud BEFORE the foreground cloud;
              // never use translucent fills that reveal overlapping outlines.
              if (condition == WeatherCondition.cloudy)
                Positioned.fill(child: Transform.translate(
                  offset: Offset(-28 + (r - .5) * 6, -20 + (f - .5) * 3),
                  child: Transform.scale(scale: .62,
                    child: _vector('weather_cloud.svg')))),
              // All storm elements use the SAME cloud coordinate system.
              // Paint order is rain BEHIND opaque lightning, then the opaque
              // cloud in FRONT. Keep all six storm rain lanes active even
              // during strikes; the bolts themselves occlude intersecting rain.
              if (rainy) Positioned.fill(child: Transform.translate(
                offset: cloudOffset,
                child: CustomPaint(painter: _RainLinesPainter(
                  progress: reduce ? 0 : rain.value,
                  heavy: condition == WeatherCondition.heavyRain || storm,
                  still: reduce, storm: storm)))),
              if (storm) ...[
                Positioned.fill(child: Transform.translate(offset: cloudOffset,
                  child: _AnimatedStormStrike(
                    asset: 'weather_storm.svg', opacity: rightStrike,
                    reveal: rightReveal))),
                Positioned.fill(child: Transform.translate(offset: cloudOffset,
                  child: _AnimatedStormStrike(
                    asset: 'weather_storm_left.svg', opacity: leftStrike,
                    reveal: leftReveal))),
              ],
              if (cloudy) Positioned.fill(child: Transform.translate(
                offset: Offset(condition == WeatherCondition.partlyCloudy
                    ? 14 + (w - .5) * 4 : cloudOffset.dx,
                  condition == WeatherCondition.partlyCloudy
                    ? (f - .5) * 4 + 13 : cloudOffset.dy),
                child: Transform.scale(
                  scale: condition == WeatherCondition.partlyCloudy ? .81 : 1.0,
                  child: _vector('weather_cloud.svg')))),
              if (windy) Positioned.fill(child: Transform.translate(
                offset: Offset((w - .5) * 11, (f - .5) * 3), child: _vector('weather_wind.svg'))),
              if (!cloudy && !sun && !night && !windy) Positioned.fill(
                child: Transform.translate(offset: Offset((w - .5) * 3, (f - .5) * 3),
                child: _vector('weather_cloud.svg'))),
            ]);
          },
        )),
      ),
    );
  }
}

/// The strike occupies only a small part of a cycle; outside that window
/// it is completely absent rather than lingering as a static weather icon.
/// Both windows are separated by pauses so the weather stays calm.
double _strikeVisibility(double cycle, double start, double end) {
  if (cycle <= start || cycle >= end) return 0;
  final t = (cycle - start) / (end - start);
  if (t < .24) return Curves.easeOutCubic.transform(t / .24);
  if (t < .58) return 1;
  return 1 - Curves.easeInCubic.transform((t - .58) / .42);
}

double _strikeReveal(double cycle, double start, double end) {
  if (cycle <= start) return 0;
  final t = ((cycle - start) / (end - start)).clamp(0.0, 1.0);
  return Curves.easeOutCubic.transform((t / .45).clamp(0.0, 1.0));
}

/// A downward reveal of the vector bolt under an opaque cloud; the opacity
/// and clipping are animated independently of cloud/rain motion.
class _AnimatedStormStrike extends StatelessWidget {
  const _AnimatedStormStrike({required this.asset,
    required this.opacity, required this.reveal});
  final String asset;
  final double opacity;
  final double reveal;

  @override
  Widget build(BuildContext context) => Opacity(
    // Lightning is an opaque front layer whenever visible. Fading the whole
    // bolt would let blue rain show THROUGH its yellow fill during flashes.
    // The existing timed strike windows and downward reveal still animate.
    opacity: opacity > 0.0 ? 1.0 : 0.0,
    child: ClipRect(
      clipper: _StrikeRevealClipper(reveal),
      child: _vector(asset),
    ),
  );
}

class _StrikeRevealClipper extends CustomClipper<Rect> {
  const _StrikeRevealClipper(this.reveal);
  final double reveal;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width,
    size.height * (.77 + .23 * reveal.clamp(0.0, 1.0)));

  @override
  bool shouldReclip(covariant _StrikeRevealClipper oldClipper) =>
    reveal != oldClipper.reveal;
}

/// Original full-density storm distribution in shared 160×140 coordinates.
/// All six raindrops continue throughout both lightning cycles; the opaque
/// SVG lightning strokes are drawn ABOVE these lines, not beside them.
const weatherStormRainLanes = <double>[55, 67, 74, 80, 96, 108];

/// Rain is authored in the 160 x 140 SVG coordinate system used by the cloud.
/// Cloud, strikes and painter share a translated parent, so their motion stays
/// coherent. Rendering order handles overlap: six continuous storm rain lanes
/// behind two fully opaque yellow/blue lightning silhouettes.
class _RainLinesPainter extends CustomPainter {
  const _RainLinesPainter({required this.progress, required this.heavy,
    required this.still, required this.storm});
  final double progress;
  final bool heavy, still, storm;

  @override
  void paint(Canvas canvas, Size size) {
    final blue = Paint()..color = const Color(0xFF2359BC)
      ..strokeWidth = size.width * (2.8 / 160)..strokeCap = StrokeCap.round;
    final light = Paint()..color = const Color(0xFF6DADDF)
      ..strokeWidth = size.width * (2.7 / 160)..strokeCap = StrokeCap.round;
    // Six original storm lanes fan naturally across the cloud underside.
    // Do not suppress drops near either strike: rain is drawn first and the
    // solid bolts (then the foreground cloud) conceal the overlapping pixels.
    const rainyLanes = <double>[57, 72, 87, 103];
    const heavyLanes = <double>[55, 66, 77, 88, 100, 108];
    final lanes = storm ? weatherStormRainLanes : (heavy ? heavyLanes : rainyLanes);
    for (var i = 0; i < lanes.length; i++) {
      final xSvg = lanes[i];
      final phase = still ? .22 + i * .10 : (progress + i * .23) % 1.0;
      final ySvg = 112 + phase * 17;
      final start = Offset(size.width * xSvg / 160, size.height * ySvg / 140);
      final finish = Offset(size.width * (xSvg - 2.7) / 160,
        size.height * (ySvg + 7.5) / 140);
      canvas.drawLine(start, finish, i.isEven ? blue : light);
    }
  }

  @override
  bool shouldRepaint(covariant _RainLinesPainter oldDelegate) =>
    progress != oldDelegate.progress || heavy != oldDelegate.heavy ||
    still != oldDelegate.still || storm != oldDelegate.storm;
}

class LivingEmptyUpdates extends StatefulWidget {
  const LivingEmptyUpdates({super.key});
  @override
  State<LivingEmptyUpdates> createState() => _LivingEmptyUpdatesState();
}

class _LivingEmptyUpdatesState extends State<LivingEmptyUpdates> with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 3600))..repeat(reverse: true);
  @override
  void dispose() {motion.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) {
    return SizedBox(width: 74, height: 68,
      child: AnimatedBuilder(animation: motion, builder: (context, _) =>
        Transform.translate(offset: Offset(0, readyReduceMotion(context) ? 0 :
          math.sin(motion.value * math.pi) * -3),
          child: _vector('empty_updates.svg'))));
  }
}
