import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

// This deliberately replaces Flutter's generated MyApp/counter starter test.
// Real onboarding/Home widget tests live in their dedicated test files.
void main() {
  test('Ready to Go keeps the approved foundation color tokens', () {
    expect(ReadyColors.canvas, const Color(0xFFFFFDF7));
    expect(ReadyColors.deepBlue, const Color(0xFF2359BC));
    expect(ReadyColors.weather, const Color(0xFFECF7FF));
    expect(ReadyColors.green, const Color(0xFF42CE7E));
  });
}
