import 'dart:ui' show lerpDouble;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/living_illustrations.dart' show readyReduceMotion;
import '../../features/home/home_ui_parts.dart';
import 'feed_query.dart';

/// A continuous shared-surface transition from the *real trigger rect* to a
/// centered floating selector. Not a dropdown/default showDialog animation.
class FeedFilterMorph extends StatefulWidget {
  const FeedFilterMorph({super.key, required this.selected,
    required this.onSelected, this.onModalChanged});
  final FeedCategory selected;
  final ValueChanged<FeedCategory> onSelected;
  final ValueChanged<bool>? onModalChanged;

  @override
  State<FeedFilterMorph> createState() => FeedFilterMorphState();
}

class FeedFilterMorphState extends State<FeedFilterMorph>
    with SingleTickerProviderStateMixin {
  final _anchor = GlobalKey();
  final _triggerFocus = FocusNode(debugLabel: 'Feed filter');
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 330),
    reverseDuration: const Duration(milliseconds: 285));
  OverlayEntry? _overlay;
  Rect? _origin;
  bool _modal = false;
  bool _busy = false;
  bool _closing = false;
  int _transitionGeneration = 0;

  /// Returns true when the Flutter Back action was consumed by the filter.
  bool dismissPanel() {
    if (!_modal) return false;
    _dismiss();
    return true;
  }

  bool get _reduce => readyReduceMotion(context);

  @override
  void dispose() {
    _overlay?.remove();
    _overlay?.dispose();
    _motion.dispose();
    _triggerFocus.dispose();
    super.dispose();
  }

  void _open() {
    if (_busy || _modal) return;
    final render = _anchor.currentContext?.findRenderObject();
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject();
    if (render is! RenderBox || overlayBox is! RenderBox || !render.hasSize) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _origin = (render.localToGlobal(Offset.zero, ancestor: overlayBox) & render.size);
    _modal = true;
    _busy = true;
    _closing = false;
    final generation = ++_transitionGeneration;
    widget.onModalChanged?.call(true);
    _overlay = OverlayEntry(builder: (ctx) => _buildOverlay(ctx));
    overlay.insert(_overlay!);
    if (_reduce) {
      _motion.value = 1;
      _busy = false;
    } else {
      _motion.forward(from: 0).whenComplete(() {
        if (!mounted || generation != _transitionGeneration) return;
        _busy = false;
        _overlay?.markNeedsBuild();
      });
    }
    setState(() {});
  }

  void _dismiss({FeedCategory? selected}) {
    if (!_modal || _closing) return;
    // Apply to the source while covered by the selector's closing morph.
    if (selected != null && selected != widget.selected) widget.onSelected(selected);
    _busy = true;
    _closing = true;
    final generation = ++_transitionGeneration;
    Future<void> finish() async {
      if (_reduce) {
        _motion.value = 0;
      } else {
        await _motion.reverse();
      }
      if (!mounted || generation != _transitionGeneration) return;
      _overlay?.remove();
      _overlay?.dispose();
      _overlay = null;
      _modal = false;
      _busy = false;
      widget.onModalChanged?.call(false);
      setState(() {});
      _triggerFocus.requestFocus();
    }
    finish();
  }

  Rect _destination(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final usableTop = media.padding.top + 12;
    final usableBottom = size.height - media.padding.bottom -
        media.viewInsets.bottom - 12;
    final width = (size.width - 32).clamp(180.0, 338.0).toDouble();
    // Longer translated text/200% fonts get an internal scroll surface.
    final maxHeight = math.max(115.0, math.min(360.0, usableBottom - usableTop));
    final height = math.min(214.0 * media.textScaler.scale(1), maxHeight);
    return Rect.fromCenter(
      center: Offset(size.width / 2, (usableTop + usableBottom) / 2),
      width: width,
      height: height,
    );
  }

  Widget _buildOverlay(BuildContext overlayContext) =>
    AnimatedBuilder(animation: _motion, builder: (ctx, _) {
      final t = Curves.easeInOutCubicEmphasized.transform(_motion.value);
      final rect = Rect.lerp(_origin, _destination(ctx), t)!;
      final content = ((_motion.value - .46) / .44).clamp(0.0, 1.0).toDouble();
      return Material(type: MaterialType.transparency, child: Stack(children: [
        Positioned.fill(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _dismiss(),
          child: ColoredBox(color: Colors.black.withOpacity(.29 * t)),
        )),
        Positioned.fromRect(rect: rect, child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(ReadyColors.selected, ReadyColors.surface, t),
            borderRadius: BorderRadius.circular(lerpDouble(100, 23, t)!),
            boxShadow: t < .05 ? const [] : [BoxShadow(
              color: const Color(0xFF202735).withOpacity(.14 * t),
              blurRadius: 26 * t, offset: Offset(0, 8 * t),
            )],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(lerpDouble(100, 23, t)!),
            child: Stack(children: [
              if (_motion.value < .54) Center(child: Opacity(
                opacity: (1 - _motion.value / .54).clamp(0.0, 1.0).toDouble(),
                child: Text(widget.selected.label, style: readyBody(14,
                  color: ReadyColors.deepBlue, weight: FontWeight.w800)),
              )),
              if (_motion.value > .45) Positioned.fill(child: Opacity(
                opacity: content,
                child: IgnorePointer(
                  ignoring: content < .96 || _busy,
                  child: CallbackShortcuts(bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): () => _dismiss(),
                  }, child: FocusScope(
                    autofocus: true,
                    child: Semantics(
                      namesRoute: true,
                      scopesRoute: true,
                      // A scoped route must own its child semantics nodes.
                      // Without this Flutter throws an assertion when the
                      // animated filter overlay becomes visible.
                      explicitChildNodes: true,
                      label: 'Filter announcements',
                      child: Padding(padding: const EdgeInsets.all(17),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Filter announcements', textAlign: TextAlign.center,
                              style: readyBody(15.5, weight: FontWeight.w900)),
                            const SizedBox(height: 13),
                            Expanded(child: SingleChildScrollView(
                              child: Column(mainAxisSize: MainAxisSize.min,
                                children: [for (final option in FeedCategory.values)
                                  Padding(padding: const EdgeInsets.only(bottom: 7),
                                    child: _option(option))]),
                            )),
                          ])),
                    )),
                  )),
                )),
            ]),
          ),
        )),
      ]));
    });

  Widget _option(FeedCategory category) {
    final selected = widget.selected == category;
    return Semantics(
      selected: selected,
      child: ReadyTapSurface(
        onTap: () => _dismiss(selected: category),
        semanticLabel: '${category.label}${selected ? ', selected' : ''}',
        background: selected ? ReadyColors.selected : const Color(0xFFF3F5F8),
        radius: 100,
        shrink: .972,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (selected) ...[
            const Icon(Icons.check_rounded, size: 16, color: ReadyColors.deepBlue),
            const SizedBox(width: 7),
          ],
          Flexible(child: Text(category.label, textAlign: TextAlign.center,
            style: readyBody(13.5,
              color: selected ? ReadyColors.deepBlue : ReadyColors.ink,
              weight: FontWeight.w800))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Opacity(opacity: _modal ? 0 : 1,
      child: IgnorePointer(ignoring: _modal,
        child: Focus(focusNode: _triggerFocus,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                 event.logicalKey == LogicalKeyboardKey.space)) {
              _open();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: SizedBox(key: _anchor,
            child: ReadyTapSurface(
              onTap: _open,
              background: ReadyColors.selected,
              radius: 100,
              semanticLabel: 'Filter announcements, ${widget.selected.label}',
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.filter_list_rounded, color: ReadyColors.deepBlue, size: 18),
                const SizedBox(width: 8),
                Text(widget.selected.label, style: readyBody(14,
                  color: ReadyColors.deepBlue, weight: FontWeight.w900)),
                const SizedBox(width: 6),
                const Icon(Icons.keyboard_arrow_down_rounded,
                  color: ReadyColors.deepBlue, size: 20),
              ])),
          ),
        ),
      ),
    );
  }
}
