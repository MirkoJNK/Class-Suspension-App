import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../widgets/living_illustrations.dart' show readyReduceMotion;

const _artRoot = 'assets/illustrations/';

/// The latest official notice gets its own *decorative*, unbranded illustration.
/// Three original SVG layers follow separate motion phases. Official text and
/// action semantics remain in the parent card, never inside moving artwork.
class LivingAnnouncementPaper extends StatefulWidget {
  const LivingAnnouncementPaper({super.key, required this.active,
    this.size = 112});

  final bool active;
  final double size;

  @override
  LivingAnnouncementPaperState createState() =>
      LivingAnnouncementPaperState();
}

class LivingAnnouncementPaperState extends State<LivingAnnouncementPaper>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _idle = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 7200));
  late final AnimationController _arrival = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 570));
  late final AnimationController _pickup = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 230));

  // Keep expensive vector widget configuration stable between motion frames.
  late final Widget _rearArt = SvgPicture.asset(
    '${_artRoot}feed_paper_back.svg', fit: BoxFit.fill,
    excludeFromSemantics: true);
  late final Widget _frontArt = SvgPicture.asset(
    '${_artRoot}feed_paper_front.svg', fit: BoxFit.fill,
    excludeFromSemantics: true);
  late final Widget _cornerArt = SvgPicture.asset(
    '${_artRoot}feed_paper_corner.svg', fit: BoxFit.contain,
    excludeFromSemantics: true);

  bool _arrived = false;
  bool _opening = false;
  bool _lifecycleActive = true;

  @visibleForTesting
  bool get debugIdling => _idle.isAnimating;

  @visibleForTesting
  double get debugPickupProgress => _pickup.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant LivingAnnouncementPaper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _syncMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleActive = state == AppLifecycleState.resumed;
    if (mounted) _syncMotion();
  }

  void _syncMotion() {
    if (!mounted) return;
    final reduce = readyReduceMotion(context);
    final canMove = widget.active && TickerMode.of(context) &&
        _lifecycleActive && !reduce;
    if (reduce) {
      _idle.stop();
      _arrival.stop();
      _arrival.value = 1;
      _arrived = true;
      _pickup.stop();
      _pickup.value = 0;
      _opening = false;
    } else if (canMove) {
      if (!_idle.isAnimating) _idle.repeat();
      if (!_arrived) {
        _arrived = true;
        _arrival.forward();
      } else if (_arrival.value < 1 && !_arrival.isAnimating) {
        _arrival.forward();
      }
    } else {
      _idle.stop();
      _arrival.stop();
      _pickup.stop();
      if (_opening) {
        _opening = false;
        _pickup.value = 0;
      }
    }
  }

  /// Press-down begins the pickup *before* the route is pushed. Cancelling a
  /// gesture releases the page without opening anything.
  void setPressed(bool pressed) {
    if (!mounted || !widget.active || _opening || readyReduceMotion(context)) {
      return;
    }
    _pickup.animateTo(pressed ? .56 : 0,
      duration: Duration(milliseconds: pressed ? 110 : 170),
      curve: Curves.easeOutCubic);
  }

  /// Start the meaningful paper-straightening movement synchronously, then
  /// let the caller navigate immediately. This is never a navigation gate.
  void beginOpening() {
    if (!mounted || !widget.active || readyReduceMotion(context) || _opening) {
      return;
    }
    _opening = true;
    _pickup.animateTo(1, duration: const Duration(milliseconds: 235),
      curve: Curves.easeOutCubic).whenCompleteOrCancel(() {
      if (!mounted) return;
      _opening = false;
      _pickup.animateBack(0, duration: const Duration(milliseconds: 290),
        curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle.dispose();
    _arrival.dispose();
    _pickup.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    return RepaintBoundary(child: ExcludeSemantics(child: SizedBox(
      width: widget.size,
      height: widget.size * 1.08,
      child: AnimatedBuilder(
        animation: Listenable.merge([_idle, _arrival, _pickup]),
        builder: (context, _) {
          final phase = _idle.value * math.pi * 2;
          // The page stays composed, rather than frozen halfway through an
          // entrance, when its tab is not yet visible.
          final arrived = reduced || (!_arrived && !widget.active)
              ? 1.0
              : Curves.easeOutCubic.transform(_arrival.value);
          final pickup = reduced ? 0.0 : _pickup.value;
          final frontAngle = (-.074 + .019 * math.sin(phase)) * (1 - pickup);
          final rearAngle = .115 + .013 * math.sin(phase * .83 + 1.35) -
              .029 * pickup;
          final frontY = 1.45 * math.sin(phase + .15) - 8 * pickup +
              (1 - arrived) * 9;
          final rearY = 1.1 * math.sin(phase * .83 + 1.35) +
              (1 - arrived) * -8;
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(left: widget.size * .29, top: widget.size * .12,
              width: widget.size * .63, height: widget.size * .87,
              child: Transform.translate(
                offset: Offset(2 * (1 - arrived) - 1.5 * pickup, rearY),
                child: Transform.rotate(angle: rearAngle,
                  alignment: Alignment.center,
                  child: Opacity(opacity: .66 + .34 * arrived,
                    child: _rearArt)))),
            Positioned(left: widget.size * .095, top: widget.size * .035,
              width: widget.size * .725, height: widget.size * .94,
              child: Transform.translate(offset: Offset(
                .95 * math.sin(phase * .91) - 2.8 * pickup -
                  3 * (1 - arrived), frontY),
                child: Transform.rotate(angle: frontAngle,
                  alignment: Alignment.center,
                  child: Transform.scale(scale: 1 + .045 * pickup,
                    alignment: Alignment.center,
                    child: Opacity(opacity: .70 + .30 * arrived,
                      child: Stack(clipBehavior: Clip.none, children: [
                        Positioned.fill(child: _frontArt),
                        Positioned(right: 2, top: 3,
                          width: widget.size * .155,
                          height: widget.size * .16,
                          child: Transform.rotate(
                            angle: reduced ? 0 : .045 *
                              math.sin(phase + .8) - .085 * pickup,
                            alignment: Alignment.topRight,
                            child: _cornerArt)),
                      ]))))),
            ),
          ]);
        },
      ),
    )));
  }
}
