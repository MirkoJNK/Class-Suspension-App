import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/weather_preview_scenarios.dart';
import 'package:ready_to_go/src/features/developer/compact_preview_page.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

void main() {
  test('manual preset budget remains exactly five app and four weather entries', () {
    expect(AppPreset.values.length, 5);
    expect(appPresetLabels.length, 5);
    expect(weatherPresetLabels.length, 4);
  });
  testWidgets('weather picker uses four compact choices and applies selected fixture', (tester) async {
    WeatherPreviewScenario? applied;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(()=>tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: readyTheme(), home: Builder(builder: (context)=>Scaffold(
      body: TextButton(child: const Text('Open'), onPressed: ()=>Navigator.of(context).push(MaterialPageRoute<void>(builder: (_)=>CompactWeatherPreviewPage(
        active: WeatherPreviewScenario.sunnyDay, onApply: (scene)=>applied=scene))))))));
    await tester.tap(find.text('Open')); await tester.pumpAndSettle();
    expect(find.byType(ExpansionTile), findsNothing);
    for(final label in weatherPresetLabels) { expect(find.text(label), findsOneWidget); }
    await tester.tap(find.text('Availability')); await tester.pump();
    await tester.tap(find.byType(DropdownButtonFormField<WeatherPreviewScenario>)); await tester.pumpAndSettle();
    await tester.tap(find.text('Unavailable without cache').last); await tester.pumpAndSettle();
    await tester.tap(find.text('Apply scenario')); await tester.pumpAndSettle();
    expect(applied, WeatherPreviewScenario.apiUnavailable);
  });
}
