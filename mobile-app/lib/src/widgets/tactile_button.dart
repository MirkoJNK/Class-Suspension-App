import 'package:flutter/material.dart';
import '../theme/ready_theme.dart';

class TactileButton extends StatefulWidget {
  const TactileButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  State<TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<TactileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedContainer(
        duration: Duration(milliseconds: _pressed ? 115 : 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _pressed ? 3 : 0, 0),
        decoration: BoxDecoration(
          color: enabled ? ReadyColors.deepBlue : const Color(0xFFB3BFCE),
          borderRadius: BorderRadius.circular(17),
          boxShadow: enabled && !_pressed
              ? const [BoxShadow(color: Color(0xFF173D81), offset: Offset(0, 4))]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: enabled ? widget.onPressed : null,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) { if (mounted) setState(() => _pressed = false); } : null,
            onTapCancel: enabled ? () { if (mounted) setState(() => _pressed = false); } : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: widget.busy
                    ? const SizedBox(
                        height: 22, width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : Text(
                        widget.label,
                        style: readyBody(16, color: Colors.white, weight: FontWeight.w800),
                      ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
