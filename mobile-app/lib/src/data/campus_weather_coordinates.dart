import '../domain/campus_weather_models.dart';
import '../domain/setup_selection.dart';
import 'school_directory.dart';

/// Audited development-only map entry: University of San Carlos Talamban
/// Campus OpenStreetMap way 459927080, lat 10.35583, lon 123.90894
/// https://mapcarta.com/W459927080 (retrieved November 22, 2026).
/// This is keyed by BOTH explicit preview IDs, not a loose city/name match.
/// Preview IDs are not valid as production directory identifiers.
const Map<String, CampusCoordinates> verifiedPreviewCampuses = {
  'usc-preview|usc-talamban': CampusCoordinates(10.35583, 123.90894),
  'preview-usc|preview-usc-talamban': CampusCoordinates(10.35583, 123.90894),
};

/// Never geocode guessed name/city text or fall back to phone GPS.
/// New profiles carry directory-supplied coordinates. For legacy profiles,
/// re-query the trusted directory by exact school+campus IDs.
Future<CampusCoordinates?> resolveCampusCoordinates(StudentProfile profile, {
  SchoolDirectory? directory,
}) async {
  if (profile.schoolId.startsWith('preview-') ||
      profile.campusId.startsWith('preview-') ||
      profile.schoolId == 'usc-preview' ||
      profile.schoolId == 'ctu-cebu-fixture') {
    return verifiedPreviewCampuses['${profile.schoolId}|${profile.campusId}'];
  }
  if (profile.latitude != null && profile.longitude != null) {
    final known = CampusCoordinates(profile.latitude!, profile.longitude!);
    if (known.valid) return known;
  }
  try {
    final schools = await (directory ?? SchoolDirectory(previewCatalog: false)).load();
    for (final school in schools) {
      if (school.id != profile.schoolId) continue;
      for (final campus in school.campuses) {
        if (campus.id != profile.campusId) continue;
        if (campus.latitude == null || campus.longitude == null) return null;
        final location = CampusCoordinates(campus.latitude!, campus.longitude!);
        return location.valid ? location : null;
      }
    }
  } catch (_) {
    // Missing backend/unreachable directory: the correct answer is unknown.
  }
  return null;
}
