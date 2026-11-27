import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The original SVG is rendered verbatim. Eye overlay is visual-only and does
/// not alter or replace the owner-approved asset.
class SoftCloud extends StatefulWidget {
  const SoftCloud({super.key, required this.width, this.interactive = false,
    this.celebrate = false, this.pauseMotion = false});
  final double width;
  final bool interactive;
  final bool celebrate;
  /// Handoff-only: park idle animations while a traveling copy is visible.
  /// All existing callers keep their original animation behavior by default.
  final bool pauseMotion;

  @override
  State<SoftCloud> createState() => _SoftCloudState();
}

class _SoftCloudState extends State<SoftCloud> with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _float;
  late final AnimationController _blink;
  late final AnimationController _reaction;
  Timer? _blinkTimer;
  Timer? _initialBlink;

  bool get _reduceMotion {
    final media = MediaQuery.maybeOf(context);
    return (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
  }

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
    _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
    _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 125),
      reverseDuration: const Duration(milliseconds: 115));
    _reaction = AnimationController(vsync: this, duration: const Duration(milliseconds: 440));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_reduceMotion || widget.pauseMotion) {
        _entrance.value = 1;
      } else {
        _entrance.forward();
        _float.repeat(reverse: true);
        _initialBlink = Timer(const Duration(milliseconds: 1050), _blinkOnce);
      }
    });
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 5700), (_) => _blinkOnce());
  }

  void _blinkOnce() {
    if (!mounted || _reduceMotion || widget.pauseMotion || _blink.isAnimating) return;
    _blink.forward(from: 0).then((_) {
      if (mounted) _blink.reverse();
    });
  }

  void _tapReaction() {
    if (_reduceMotion || widget.pauseMotion || _reaction.isAnimating) return;
    _reaction.forward(from: 0);
    _blinkOnce();
  }

  @override
  void didUpdateWidget(covariant SoftCloud oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pauseMotion != oldWidget.pauseMotion) {
      if (widget.pauseMotion) {
        _float.stop(); _float.value = 0;
        _reaction.stop(); _reaction.value = 0;
        _entrance.value = 1;
      } else if (!_reduceMotion) {
        _entrance.value = 1;
        _float.repeat(reverse: true);
      }
    }
    if (widget.celebrate && !oldWidget.celebrate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tapReaction();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion || widget.pauseMotion) {
      _float.stop();
      _float.value = 0;
      _reaction.stop();
      _reaction.value = 0;
      _entrance.value = 1;
    } else if (!_float.isAnimating) {
      _float.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _initialBlink?.cancel();
    _blinkTimer?.cancel();
    _entrance.dispose();
    _float.dispose();
    _blink.dispose();
    _reaction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.width * (140 / 160);
    final image = AnimatedBuilder(
      animation: Listenable.merge([_entrance, _float, _blink, _reaction]),
      child: SizedBox(
        width: widget.width,
        height: height,
        child: SvgPicture.asset(
          'assets/mascot/download.svg',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
      builder: (context, child) {
        final reaction = math.sin(math.pi * _reaction.value);
        final floatUp = _reduceMotion ? 0.0 : -3.5 * Curves.easeInOut.transform(_float.value);
        final lift = _reduceMotion ? 0.0 : -7 * reaction;
        final scale = _reduceMotion ? 1.0 : 1 - 0.015 * reaction;
        final entrance = Curves.easeOutCubic.transform(_entrance.value);
        return Opacity(
          opacity: entrance,
          child: Transform.translate(
            offset: Offset(0, floatUp + lift + 10 * (1 - entrance)),
            child: Transform.scale(
              scale: scale,
              child: SizedBox(
                width: widget.width,
                height: height,
                child: Stack(children: [
                  child!,
                  if (_blink.value > .42 && !_reduceMotion)
                    Positioned.fill(child: CustomPaint(painter: const _BlinkPainter())),
                ]),
              ),
            ),
          ),
        );
      },
    );

    if (!widget.interactive) {
      return Semantics(image: true, label: 'Soft Cloud mascot', child: image);
    }
    return Semantics(
      label: 'Tap Soft Cloud for a little reaction',
      button: true,
      onTap: _tapReaction,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tapReaction,
        child: image,
      ),
    );
  }
}

class _BlinkPainter extends CustomPainter {
  const _BlinkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 160, size.height / 140);
    final cover = Paint()..color = Colors.white;
    final lid = Paint()
      ..color = const Color(0xFF202735)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    for (final x in [60.0, 104.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 85), width: 15, height: 23),
          const Radius.circular(6),
        ),
        cover,
      );
      canvas.drawLine(Offset(x - 4.2, 85), Offset(x + 4.2, 85), lid);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
