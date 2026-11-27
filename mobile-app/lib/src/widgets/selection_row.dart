import 'package:flutter/material.dart';
import '../theme/ready_theme.dart';

class SelectionRow extends StatelessWidget {
  const SelectionRow({
    super.key, required this.label, required this.selected, required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 210),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? ReadyColors.selected : ReadyColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? ReadyColors.blue : ReadyColors.edge,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  Expanded(child: Text(label, style: readyBody(15, weight: selected
                      ? FontWeight.w800 : FontWeight.w600))),
                  if (selected) ...[
                    const SizedBox(width: 10),
                    const Icon(Icons.check_circle_rounded,
                      size: 22, color: ReadyColors.deepBlue),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
