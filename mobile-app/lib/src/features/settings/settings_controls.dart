import 'package:flutter/material.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/living_illustrations.dart';

/// Switch with the approved blue/gray track and a real traveling thumb.
/// The parent row provides the keyboard, focus and semantic interaction.
class ReadySwitchVisual extends StatelessWidget {
  const ReadySwitchVisual({super.key, required this.value, this.enabled = true});
  final bool value, enabled;

  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    return ExcludeSemantics(child: AnimatedContainer(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 205),
      curve: Curves.easeOutCubic,
      width: 48, height: 28,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: value ? ReadyColors.blue : const Color(0xFFB1BAC6),
        borderRadius: BorderRadius.circular(99)),
      child: AnimatedAlign(
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        duration: reduced ? Duration.zero : const Duration(milliseconds: 205),
        curve: Curves.easeOutCubic,
        child: Container(width: 22, height: 22,
          decoration: const BoxDecoration(shape: BoxShape.circle,
            color: Colors.white, boxShadow: [BoxShadow(
              color: Color(0x290E2C5C), blurRadius: 2, offset: Offset(0, 1))])),
      ),
    ));
  }
}

class ReadySwitchRow extends StatelessWidget {
  const ReadySwitchRow({super.key, required this.label, required this.value,
    required this.onChanged, this.subtitle, this.enabled = true});
  final String label;
  final String? subtitle;
  final bool value, enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true, label: label, toggled: value, enabled: enabled,
    child: Material(color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? () => onChanged(!value) : null,
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(15),
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 57),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: readyBody(14, weight: FontWeight.w800)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!, style: readyBody(12.5, color: ReadyColors.secondary)),
                  ],
                ])),
              const SizedBox(width: 14),
              ReadySwitchVisual(value: value, enabled: enabled),
            ])),
        ),
      ),
    ),
  );
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: ReadyColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: ReadyColors.edge)),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i != 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 12),
          child: Divider(color: ReadyColors.edge, height: 1)),
        children[i],
      ],
    ]),
  );
}

class SettingsValueRow extends StatelessWidget {
  const SettingsValueRow({super.key, required this.label, required this.value,
    required this.onTap, this.enabled = true});
  final String label, value;
  final VoidCallback onTap;
  final bool enabled;
  @override
  Widget build(BuildContext context) => Material(color: Colors.transparent,
    child: InkWell(onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(15),
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 55),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            Expanded(child: Text(label, style: readyBody(14, weight: FontWeight.w700))),
            Text(value, style: readyBody(14, weight: FontWeight.w800,
              color: enabled ? ReadyColors.ink : ReadyColors.secondary)),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: ReadyColors.secondary, size: 20),
          ])),
      )),
  );
}
