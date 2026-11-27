import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../services/onboarding_audio.dart';
import '../../theme/ready_theme.dart';

/// Named, source-backed timing landmarks for the one-time face-only intro.
/// Eye holds are deliberately long enough to register as curious glances.
class SoftCloudIntroTiming {
  const SoftCloudIntroTiming._();

  static const int totalMs = 3200;
  static const int leftBeginMs = 160;
  static const int leftReachedMs = 395;
  static const int leftHoldEndMs = 860;
  static const int rightReachedMs = 1180;
  static const int rightHoldEndMs = 1650;
  static const int centerReachedMs = 1860;
  static const int blinkBeginMs = 2010;
  static const int blinkEndMs = 2190;
  static const int revealBeginMs = 2200;
  static const int revealEndMs = 2780;
  static const int moveBeginMs = 2530;
  static const int moveEndMs = 3150;
  static const int pageFadeBeginMs = 2450;
  static const int pageFadeEndMs = totalMs;

  static const int leftHoldMs = leftHoldEndMs - leftReachedMs;
  static const int rightHoldMs = rightHoldEndMs - rightReachedMs;
}

/// One-time full-viewport cover that reveals the unchanged SVG mascot before
/// allowing the accepted Welcome layout to become interactive.
/// The face uses the original SVG's exact eye/mouth geometry.
class SoftCloudIntro extends StatefulWidget {
  const SoftCloudIntro({
    super.key,
    required this.welcomeMascotKey,
    required this.onComplete,
    required this.onCue,
    this.onGreeting,
  });

  final GlobalKey welcomeMascotKey;
  final VoidCallback onComplete;
  final ValueChanged<SoftCloudCue> onCue;
  final VoidCallback? onGreeting;

  @override
  State<SoftCloudIntro> createState() => _SoftCloudIntroState();
}

class _SoftCloudIntroState extends State<SoftCloudIntro>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _waitingBlink;
  bool _started = false;
  bool _focused = false;
  bool _done = false;
  bool _leftPlayed = false;
  bool _rightPlayed = false;
  bool _revealPlayed = false;
  Rect? _targetRect;
  Size? _lastLayoutSize;

  bool get _reduceMotion {
    final media = MediaQuery.maybeOf(context);
    return (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: SoftCloudIntroTiming.totalMs),
    )..addListener(_milestones)
     ..addStatusListener((status) {
       if (status == AnimationStatus.completed) _complete();
     });
    _waitingBlink = AnimationController(vsync: this,
      duration: const Duration(milliseconds: 5700));
  }

  void _activate() {
    if (_started || _done || !mounted) return;
    setState(() => _started = true);
    _waitingBlink.stop();
    FocusManager.instance.primaryFocus?.unfocus();
    // Call the audio boundary synchronously inside the actual greeting event.
    if (!_reduceMotion) widget.onGreeting?.call();
    if (_reduceMotion) {
      _complete();
    } else {
      _controller.forward(from: 0);
    }
  }

  void _measureTarget() {
    final ownBox = context.findRenderObject();
    final targetBox = widget.welcomeMascotKey.currentContext?.findRenderObject();
    if (ownBox is! RenderBox || targetBox is! RenderBox ||
        !ownBox.hasSize || !targetBox.hasSize) return;
    final origin = targetBox.localToGlobal(Offset.zero) -
        ownBox.localToGlobal(Offset.zero);
    _targetRect = origin & targetBox.size;
  }

  double get _elapsedMs => _controller.value * SoftCloudIntroTiming.totalMs;

  void _milestones() {
    if (!_leftPlayed && _elapsedMs >= SoftCloudIntroTiming.leftBeginMs) {
      _leftPlayed = true;
      widget.onCue(SoftCloudCue.introPopLeft);
    }
    if (!_rightPlayed && _elapsedMs >= SoftCloudIntroTiming.leftHoldEndMs) {
      _rightPlayed = true;
      widget.onCue(SoftCloudCue.introPopRight);
    }
    if (!_revealPlayed && _elapsedMs >= SoftCloudIntroTiming.revealBeginMs) {
      _revealPlayed = true;
      widget.onCue(SoftCloudCue.introReveal);
    }
  }

  void _complete() {
    if (_done || !mounted) return;
    _done = true;
    widget.onComplete();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion) {
      _waitingBlink.stop();
      if (_started && !_done && _controller.isAnimating) {
        _controller.stop();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _complete();
        });
      }
    } else if (!_started && !_waitingBlink.isAnimating) {
      _waitingBlink.repeat();
    }
  }

  @override
  void dispose() {
    _waitingBlink.dispose();
    _controller.dispose();
    super.dispose();
  }

  double _interval(double value, num begin, num end) {
    final ratio = ((value - begin) / (end - begin)).clamp(0.0, 1.0).toDouble();
    return Curves.easeInOutCubic.transform(ratio);
  }

  @override
  Widget build(BuildContext context) {
    return Material(type: MaterialType.transparency,
      child: LayoutBuilder(builder: (context, constraints) {
          final layoutSize = constraints.biggest;
          if (layoutSize != _lastLayoutSize) {
            _lastLayoutSize = layoutSize;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_done) setState(_measureTarget);
            });
          }
          return AnimatedBuilder(animation: Listenable.merge([_controller,
              _waitingBlink]), builder: (context, _) {
            final ms = _elapsedMs;
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final target = _targetRect;
            // Keep the isolated face the same size and aspect as the SVG it
            // belongs to; only its position changes during the reveal.
            final width = (target?.width ?? math.min(254.0, size.width * .68))
                .clamp(145.0, 290.0).toDouble();
            final start = Rect.fromCenter(
              center: Offset(size.width * .5, size.height * .43),
              width: width, height: width * (140 / 160),
            );
            final end = target ?? start;
            final travel = _interval(ms,
              SoftCloudIntroTiming.moveBeginMs, SoftCloudIntroTiming.moveEndMs);
            final rect = Rect.lerp(start, end, travel)!;
            final faceReveal = _interval(ms,
              SoftCloudIntroTiming.revealBeginMs, SoftCloudIntroTiming.revealEndMs);
            final pageReveal = _interval(ms,
              SoftCloudIntroTiming.pageFadeBeginMs,
              SoftCloudIntroTiming.pageFadeEndMs);
            // Left and right holds are separate from travel: a quick sweep
            // without a lingering gaze is no longer acceptable.
            final double glance;
            if (ms < SoftCloudIntroTiming.leftBeginMs) {
              glance = 0;
            } else if (ms < SoftCloudIntroTiming.leftReachedMs) {
              glance = -5 * _interval(ms, SoftCloudIntroTiming.leftBeginMs,
                  SoftCloudIntroTiming.leftReachedMs);
            } else if (ms < SoftCloudIntroTiming.leftHoldEndMs) {
              glance = -5;
            } else if (ms < SoftCloudIntroTiming.rightReachedMs) {
              glance = -5 + 10 * _interval(ms,
                  SoftCloudIntroTiming.leftHoldEndMs,
                  SoftCloudIntroTiming.rightReachedMs);
            } else if (ms < SoftCloudIntroTiming.rightHoldEndMs) {
              glance = 5;
            } else if (ms < SoftCloudIntroTiming.centerReachedMs) {
              glance = 5 * (1 - _interval(ms,
                  SoftCloudIntroTiming.rightHoldEndMs,
                  SoftCloudIntroTiming.centerReachedMs));
            } else {
              glance = 0;
            }
            final revealBlink = ms >= SoftCloudIntroTiming.blinkBeginMs &&
                    ms < SoftCloudIntroTiming.blinkEndMs
                ? math.sin((ms - SoftCloudIntroTiming.blinkBeginMs) /
                      (SoftCloudIntroTiming.blinkEndMs -
                          SoftCloudIntroTiming.blinkBeginMs) * math.pi)
                    .clamp(0.0, 1.0).toDouble()
                : 0.0;
            final idleMs = _waitingBlink.value * 5700;
            final idleBlink = _reduceMotion || idleMs < 5460 ? 0.0 :
                (idleMs < 5585 ? (idleMs - 5460) / 125 :
                    (5700 - idleMs) / 115).clamp(0.0, 1.0).toDouble();
            final blink = _started ? revealBlink : idleBlink;
            // The original painted eyes are at y=85 in the SVG viewBox.
            final eyeY = start.top + start.height * (85 / 140);
            final eyeBottom = eyeY + start.height * (8 / 140);
            final labelTop = eyeBottom + 28;
            return Stack(fit: StackFit.expand, children: [
              // The waiting label is the only text on the face-only canvas.
              ColoredBox(color: ReadyColors.selected.withValues(alpha: 1 - pageReveal)),
              Positioned.fromRect(rect: rect,
                child: Stack(fit: StackFit.expand, children: [
                  Opacity(opacity: faceReveal,
                    child: SvgPicture.asset('assets/mascot/download.svg',
                      excludeFromSemantics: true, fit: BoxFit.fill)),
                  Opacity(opacity: 1 - faceReveal,
                    child: CustomPaint(painter: _OriginalFacePainter(
                      glance: glance, blink: blink,
                      smileOpacity: _started ? _interval(ms, 0, 160) : 0))),
                ]),
              ),
              if (!_started)
                Positioned.fill(
                  child: Semantics(button: true, label: 'Tap to say hello',
                    onTap: _activate, excludeSemantics: true,
                    child: FocusableActionDetector(
                      onShowFocusHighlight: (value) {
                        if (mounted && !_started) setState(() => _focused = value);
                      },
                      shortcuts: const <ShortcutActivator, Intent>{
                        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
                      },
                      actions: <Type, Action<Intent>>{
                        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
                          _activate();
                          return null;
                        }),
                      },
                      child: GestureDetector(
                        key: const ValueKey('soft-cloud-greeting'),
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: _activate,
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: _focused ? ReadyColors.deepBlue : Colors.transparent, width: 2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Stack(children: [
                            Positioned(top: labelTop, left: 0, right: 0,
                              child: Text('Tap to say hello', textAlign: TextAlign.center,
                                style: readyBody(15, color: ReadyColors.deepBlue)
                                  .copyWith(decoration: TextDecoration.none))),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              if (_started) const Positioned.fill(child: AbsorbPointer(
                child: SizedBox.expand())),
            ]);
          });
        }),
    );
  }
}

class _OriginalFacePainter extends CustomPainter {
  const _OriginalFacePainter({required this.glance, required this.blink,
    required this.smileOpacity});
  final double glance;
  final double blink;
  final double smileOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 160, size.height / 140);
    final ink = Paint()..color = ReadyColors.ink;
    for (final center in [60.0, 104.0]) {
      canvas.drawOval(Rect.fromCenter(
        center: Offset(center + glance, 85),
        width: 10, height: 15 * (1 - blink) + .6,
      ), ink);
    }
    final smile = Path()
      ..moveTo(72, 97)
      ..quadraticBezierTo(82, 107, 92, 97);
    canvas.drawPath(smile, Paint()
      ..color = ReadyColors.ink.withValues(alpha: smileOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OriginalFacePainter old) =>
      old.glance != glance || old.blink != blink ||
      old.smileOpacity != smileOpacity;
}
