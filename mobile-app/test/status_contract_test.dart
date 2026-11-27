import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/status_repository.dart';

void main() {
  test('unverified status is rejected even if it says ongoing', () {
    expect(() => VerifiedStatus.fromJson({
      'official': false,
      'statusLabel': 'Classes ongoing',
      'issuer': 'Unknown',
      'updatedAt': '2026-11-21T06:00:00+08:00',
      'details': '',
    }), throwsFormatException);
  });

  test('verified complete status can be parsed', () {
    final result = VerifiedStatus.fromJson({
      'official': true,
      'statusLabel': 'Waiting for announcement',
      'issuer': 'Authorized school organization',
      'updatedAt': '2026-11-21T05:45:00+08:00',
      'details': 'No announcement recorded for this time window',
    });
    expect(result.issuer, 'Authorized school organization');
    expect(result.updatedAt.isUtc, true);
  });

  test('missing verification fails closed', () {
    expect(() => VerifiedStatus.fromJson({
      'statusLabel': 'Classes ongoing',
      'issuer': 'X',
      'updatedAt': '2026-11-21T06:00:00+08:00',
      'details': 'No announcement',
    }), throwsFormatException);
  });
}
