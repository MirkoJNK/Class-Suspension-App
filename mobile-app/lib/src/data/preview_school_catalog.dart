import '../domain/school.dart';

/// Local, fictional frontend fixtures aligned in shape with Admin v1.7.
/// These names and level offerings are NOT a verified institutional directory.
abstract final class PreviewSchoolCatalog {
  static const List<School> schools = [
    School(
      id: 'usc-preview', name: 'University of San Carlos',
      sector: SchoolSector.private,
      campuses: [
        Campus(id: 'usc-talamban', name: 'Talamban', city: 'Cebu City',
          jurisdictionId: '0730600000', levels: [EducationLevel.college, EducationLevel.graduate]),
        Campus(id: 'usc-downtown', name: 'Downtown', city: 'Cebu City',
          jurisdictionId: '0730600000', levels: [EducationLevel.college, EducationLevel.graduate]),
        Campus(id: 'usc-south-higher-ed-v16', name: 'South', city: 'Cebu City',
          jurisdictionId: '0730600000', levels: [EducationLevel.college, EducationLevel.graduate]),
      ],
    ),
    School(
      id: 'ctu-cebu-fixture', name: 'Cebu Technological University',
      sector: SchoolSector.public,
      campuses: [
        Campus(id: 'ctu-cebu-main', name: 'Main Campus', city: 'Cebu City',
          jurisdictionId: '0730600000', levels: [EducationLevel.college, EducationLevel.graduate]),
      ],
    ),
    School(
      id: 'preview-uc',
      name: 'University of Cebu',
      sector: SchoolSector.private,
      campuses: [
        Campus(
          id: 'preview-uc-main',
          name: 'Main Campus',
          city: 'Cebu City',
          jurisdictionId: '0730600000',
          levels: [
            EducationLevel.college,
            EducationLevel.seniorHigh,
            EducationLevel.juniorHigh,
          ],
        ),
        Campus(
          id: 'preview-uc-banilad',
          name: 'Banilad Campus',
          city: 'Cebu City',
          jurisdictionId: '0730600000',
          levels: [EducationLevel.college, EducationLevel.seniorHigh],
        ),
        Campus(
          id: 'preview-uc-metc',
          name: 'METC',
          city: 'Cebu City',
          jurisdictionId: '0730600000',
          levels: [EducationLevel.college],
        ),
      ],
    ),
    School(
      id: 'preview-ccnshs',
      name: 'Cebu City National Science High School',
      sector: SchoolSector.public,
      campuses: [
        Campus(
          id: 'preview-ccnshs-main',
          name: 'Main Campus',
          city: 'Cebu City',
          jurisdictionId: '0730600000',
          levels: [EducationLevel.seniorHigh, EducationLevel.juniorHigh],
        ),
      ],
    ),
  ];

  static bool isKnownFixtureSchool(String id) =>
    id == 'preview-usc' || id == 'usc-preview' ||
    schools.any((school) => school.id == id);

  /// For old preview follows, do not invent a mapping for archived North/South.
  /// The app retains the saved original ID for review and requires re-selection.
  static bool isSelectable(String schoolId, String campusId, String levelId) {
    for (final school in schools) {
      if (school.id != schoolId) continue;
      for (final campus in school.campuses) {
        if (campus.id == campusId && campus.active &&
            campus.levels.any((level) => level.id == levelId)) return true;
      }
    }
    return false;
  }
}

