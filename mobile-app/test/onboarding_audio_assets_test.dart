import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/services/onboarding_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('exactly three intro SFX are present and contain WAV PCM', () async {
    expect(OnboardingAudio.cueAssets.keys.toSet(), {
      SoftCloudCue.introPopLeft,
      SoftCloudCue.introPopRight,
      SoftCloudCue.introReveal,
    });
    expect(OnboardingAudio.cueAssets.length, 3);
    for (final file in OnboardingAudio.cueAssets.values) {
      final data = await rootBundle.load('assets/$file');
      expect(data.lengthInBytes, greaterThan(2000), reason: file);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
    }
  });
}
