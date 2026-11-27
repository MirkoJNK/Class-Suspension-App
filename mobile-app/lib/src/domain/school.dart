/// Schools and campuses are loaded from the configured trusted directory API.
/// There are intentionally no hard-coded production schools in this project.
enum EducationLevel {
  preSchool('preschool', 'Pre-school', 'Pre-school'),
  elementary('elementary', 'Elementary', 'Elementary'),
  juniorHigh('jhs', 'Junior High', 'Junior High School'),
  seniorHigh('shs', 'Senior High', 'Senior High School'),
  college('college', 'College', 'College'),
  graduate('graduate', 'Graduate', 'Graduate');

  const EducationLevel(this.id, this.shortLabel, this.accessibleLabel);
  final String id;
  final String shortLabel;
  final String accessibleLabel;

  static EducationLevel parse(String value) => values.firstWhere(
        (element) => element.id == value,
        orElse: () => throw FormatException('Unsupported education level: $value'),
      );
}

enum SchoolSector { public, private }

SchoolSector? parseSchoolSector(Object? value) {
  if (value == null) return null;
  if (value == 'public') return SchoolSector.public;
  if (value == 'private') return SchoolSector.private;
  throw const FormatException('Unknown school classification');
}

/// Unknown sector is never assumed to be Public or Private.
class School {
  const School({required this.id, required this.name, required this.campuses,
    this.sector});
  final String id;
  final String name;
  final List<Campus> campuses;
  final SchoolSector? sector;

  factory School.fromJson(Map<String, dynamic> json) {
    final campuses = json['campuses'];
    if (campuses is! List) throw const FormatException('Invalid campus directory');
    return School(
      id: requiredText(json, 'id'),
      name: requiredText(json, 'name'),
      sector: parseSchoolSector(json['schoolSector']),
      campuses: List.unmodifiable(campuses.map((entry) =>
          Campus.fromJson(Map<String, dynamic>.from(entry as Map)))),
    );
  }
}

class Campus {
  const Campus({
    required this.id,
    required this.name,
    required this.city,
    required this.levels,
    this.latitude,
    this.longitude,
    this.jurisdictionId,
    this.active = true,
  });
  final String id;
  final String name;
  final String city;
  final List<EducationLevel> levels;
  final double? latitude, longitude;
  /// Canonical, 10-digit PSGC; a string to preserve leading zero.
  final String? jurisdictionId;
  final bool active;

  factory Campus.fromJson(Map<String, dynamic> json) {
    final raw = json['levels'];
    if (raw is! List || raw.isEmpty) {
      throw const FormatException('Campus must declare supported education levels');
    }
    final jurisdiction = json['jurisdictionId'];
    if (jurisdiction != null && (jurisdiction is! String ||
        !RegExp(r'^\d{10}$').hasMatch(jurisdiction))) {
      throw const FormatException('Invalid PSGC jurisdiction');
    }
    if (json['active'] != null && json['active'] is! bool) {
      throw const FormatException('Invalid campus active flag');
    }
    final lat = json['latitude'];
    final lon = json['longitude'];
    if ((lat == null) != (lon == null) ||
        (lat != null && (lat is! num || lon is! num || !lat.isFinite || !lon.isFinite ||
        lat < -90 || lat > 90 || lon < -180 || lon > 180))) {
      throw const FormatException('Invalid campus coordinates');
    }
    return Campus(
      latitude: (lat as num?)?.toDouble(), longitude: (lon as num?)?.toDouble(),
      id: requiredText(json, 'id'),
      name: requiredText(json, 'name'),
      jurisdictionId: jurisdiction as String?,
      active: json['active'] != false,
      city: requiredText(json, 'city'),
      levels: List.unmodifiable(
        raw.map((entry) => EducationLevel.parse(entry as String)),
      ),
    );
  }
}

String requiredText(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing $key');
  }
  return value.trim();
}
