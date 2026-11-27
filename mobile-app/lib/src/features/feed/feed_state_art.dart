import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../widgets/living_illustrations.dart' show readyReduceMotion;

enum FeedArtKind { empty, search, unavailable }

/// Purpose-made blue-outlined layered artwork in the original Soft Cloud
/// family. Independent tiny float/tilt loops; never a new mascot or emoji.
class FeedStateArt extends StatefulWidget {
  const FeedStateArt({super.key, required this.kind});
  final FeedArtKind kind;

  @override
  State<FeedStateArt> createState() => _FeedStateArtState();
}

class _FeedStateArtState extends State<FeedStateArt>
    with TickerProviderStateMixin {
  late final AnimationController _float = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3400));
  late final AnimationController _detail = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800));

  @override
  void initState() {
    super.initState();
    _float.repeat(reverse: true);
    _detail.repeat(reverse: true);
  }

  @override
  void dispose() {
    _float.dispose();
    _detail.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (readyReduceMotion(context)) {
      _float.stop();
      _detail.stop();
    } else {
      if (!_float.isAnimating) _float.repeat(reverse: true);
      if (!_detail.isAnimating) _detail.repeat(reverse: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    final base = switch (widget.kind) {
      FeedArtKind.empty => 'feed_empty',
      FeedArtKind.search => 'feed_search',
      FeedArtKind.unavailable => 'feed_unavailable',
    };
    return Semantics(label: switch (widget.kind) {
      FeedArtKind.empty => 'A quiet envelope with a waiting letter',
      FeedArtKind.search => 'A paper beside a magnifying glass',
      FeedArtKind.unavailable => 'A calm folded paper illustration',
    }, image: true, child: SizedBox(width: 154, height: 135,
      child: AnimatedBuilder(animation: Listenable.merge([_float, _detail]),
        builder: (ctx, _) {
          final bob = reduced ? 0.0 : -3.6 * Curves.easeInOut.transform(_float.value);
          final tilt = reduced ? 0.0 : math.sin(_detail.value * math.pi) * .025;
          final detailOffset = reduced ? 0.0 : -3.0 * Curves.easeInOut.transform(_detail.value);
          return Stack(children: [
            Positioned.fill(child: Transform.translate(offset: Offset(0, bob),
              child: SvgPicture.asset('assets/illustrations/${base}_base.svg',
                excludeFromSemantics: true))),
            Positioned.fill(child: Transform.translate(offset: Offset(0, detailOffset),
              child: Transform.rotate(angle: tilt,
                child: SvgPicture.asset('assets/illustrations/${base}_detail.svg',
                  excludeFromSemantics: true)))),
          ]);
        }),
    ));
  }
}
