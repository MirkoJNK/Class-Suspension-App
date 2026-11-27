import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/school.dart';

void main() {
  test('valid campus catalog is parsed with derived city', () {
    final parsed = School.fromJson({
      'id': 'school-x',
      'name': 'School X',
      'campuses': [
        {
          'id': 'campus-a',
          'name': 'Campus A',
          'city': 'Cebu City',
          'levels': ['college', 'shs'],
        },
      ],
    });
    expect(parsed.campuses.single.city, 'Cebu City');
    expect(parsed.campuses.single.levels, [
      EducationLevel.college, EducationLevel.seniorHigh,
    ]);
  });

  test('invalid campus data is rejected instead of invented', () {
    expect(() => School.fromJson({
      'id': 'x', 'name': 'School X',
      'campuses': [{'id': 'a', 'name': 'Campus A', 'levels': ['college']}],
    }), throwsFormatException);
  });

  test('unrecognized education level is rejected', () {
    expect(() => EducationLevel.parse('other'), throwsFormatException);
  });
}
