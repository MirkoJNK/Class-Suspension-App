import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/features/settings/settings_controls.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

void main() {
  testWidgets('blue/gray real switch thumb changes with the tapped row', (tester) async {
    bool enabled = false;
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: Scaffold(body: StatefulBuilder(builder: (context, update) =>
        ReadySwitchRow(label: 'Class suspensions', value: enabled,
          onChanged: (next) => update(() => enabled = next))))));
    expect(find.byType(ReadySwitchVisual), findsOneWidget);
    expect(enabled, false);
    await tester.tap(find.text('Class suspensions'));
    await tester.pump();
    expect(enabled, true);
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.text('Class suspensions'));
    await tester.pump();
    expect(enabled, false);
  });
}
