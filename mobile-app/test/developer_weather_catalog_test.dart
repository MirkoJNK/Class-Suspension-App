import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/home_preview_data.dart';
import 'package:ready_to_go/src/data/weather_preview_scenarios.dart';
import 'package:ready_to_go/src/domain/home_models.dart';

void main() {
  final student = previewStudent('college');
  test('all weather scenarios grouped and current condition flags match fixture', () {
    expect(WeatherPreviewScenario.values.map((s) => s.group).toSet(), WeatherPreviewGroup.values.toSet());
    for (final s in WeatherPreviewScenario.values) {
      final snap = buildSimulatedWeather(scene: s, profile: student, now: previewAt(10));
      expect(snap != null, s.hasSampleData, reason: s.name);
      if (snap != null) {
        expect(snap.schoolId, student.schoolId);
        expect(snap.campusId, student.campusId);
        if (s.group == WeatherPreviewGroup.day) expect(snap.current?.isDay, true);
        if (s.group == WeatherPreviewGroup.night) expect(snap.current?.isDay, false);
      }
    }
  });
  test('campus differences, transition boundaries, partial payloads and stale cache', () {
    final codes = {'qa-school/qa-main':0, 'qa-school/qa-annex':61};
    final a = buildSimulatedWeather(scene: WeatherPreviewScenario.differentCampuses,
        profile: student, now: previewAt(10), campusCodes: codes)!;
    final b = buildSimulatedWeather(scene: WeatherPreviewScenario.differentCampuses,
        profile: previewStudent('college', campus: 'qa-annex'), now: previewAt(10),
        campusCodes: codes)!;
    expect(a.current!.art, WeatherCondition.sunny);
    expect(b.current!.art, WeatherCondition.rainy);
    expect(resolvePreviewStatus([], student, previewAt(10)).state, ClassState.ongoing);
    expect(resolvePreviewStatus([], previewStudent('college', campus: 'qa-annex'),
        previewAt(10)).state, ClassState.ongoing);
    final before = buildSimulatedWeather(scene: WeatherPreviewScenario.dayNightTransition,
        profile: student, now: previewAt(5, 59, 59))!;
    final after = buildSimulatedWeather(scene: WeatherPreviewScenario.dayNightTransition,
        profile: student, now: previewAt(6))!;
    expect(before.current!.isDay, false);
    expect(after.current!.isDay, true);
    final missing = buildSimulatedWeather(scene: WeatherPreviewScenario.missingMeasurements,
        profile: student, now: previewAt(10))!;
    expect(missing.current!.windSpeed, isNull);
    expect(missing.hourly.first.rainChance, isNull);
    expect(buildSimulatedWeather(scene: WeatherPreviewScenario.partialNoDaily,
        profile: student, now: previewAt(10))!.daily, isEmpty);
    final stale = buildSimulatedWeather(scene: WeatherPreviewScenario.offlineWithCache,
        profile: student, now: previewAt(10))!;
    expect(stale.isFresh(previewAt(10)), false);
    expect(buildSimulatedWeather(scene: WeatherPreviewScenario.unknownCode,
        profile: student, now: previewAt(10))!.current!.art, WeatherCondition.unknown);
  });
}
