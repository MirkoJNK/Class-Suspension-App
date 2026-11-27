import 'school.dart';

/// Keeps in-progress selections separate from committed saved preferences.
/// Changing an earlier choice invalidates later dependent choices.
class SetupSelection {
  School? school;
  Campus? campus;
  EducationLevel? level;
  bool notificationRequested = false;

  void chooseSchool(School next) {
    if (next.id == school?.id) return;
    school = next;
    campus = null;
    level = null;
  }

  void chooseCampus(Campus next) {
    if (school == null ||
        !next.active || !school!.campuses.any((candidate) =>
          candidate.id == next.id && candidate.active)) {
      throw StateError('Campus does not belong to selected school');
    }
    if (next.id == campus?.id) return;
    campus = next;
    level = null;
  }

  void chooseLevel(EducationLevel next) {
    if (campus == null || !campus!.levels.contains(next)) {
      throw StateError('Level is not supported at selected campus');
    }
    level = next;
  }

  bool get canContinueFromSchool => school != null;
  bool get canContinueFromCampus => school != null && campus != null;
  bool get canContinueFromLevel => canContinueFromCampus && level != null;

  bool get isValid => canContinueFromLevel &&
      campus!.active && school!.campuses.any((item) =>
        item.id == campus!.id && item.active) &&
      campus!.levels.contains(level);

  StudentProfile commit({required NotificationPermissionState notificationPermission}) {
    if (!isValid) throw StateError('Cannot save an incomplete setup');
    return StudentProfile(
      schoolId: school!.id,
      schoolName: school!.name,
      campusId: campus!.id,
      campusName: campus!.name,
      city: campus!.city,
      jurisdictionId: campus!.jurisdictionId,
      schoolSector: school!.sector,
      latitude: campus!.latitude,
      longitude: campus!.longitude,
      educationLevel: level!.id,
      notificationsRequested: notificationRequested,
      notificationPermission: notificationPermission,
    );
  }
}

enum NotificationPermissionState { notRequested, granted, denied, unavailable }

class StudentProfile {
  const StudentProfile({
    required this.schoolId,
    required this.schoolName,
    required this.campusId,
    required this.campusName,
    required this.city,
    this.latitude,
    this.longitude,
    this.jurisdictionId,
    this.schoolSector,
    required this.educationLevel,
    required this.notificationsRequested,
    required this.notificationPermission,
  });

  final String schoolId;
  final String schoolName;
  final String campusId;
  final String campusName;
  final String city;
  final double? latitude, longitude;
  final String? jurisdictionId;
  final SchoolSector? schoolSector;
  final String educationLevel;
  final bool notificationsRequested;
  final NotificationPermissionState notificationPermission;

  Map<String, dynamic> toJson() => {
        'schoolId': schoolId,
        'schoolName': schoolName,
        'campusId': campusId,
        'campusName': campusName,
        'city': city,
        if (jurisdictionId != null) 'jurisdictionId': jurisdictionId,
        if (schoolSector != null) 'schoolSector': schoolSector!.name,
        if (latitude != null && longitude != null) ...{'latitude': latitude, 'longitude': longitude},
        'educationLevel': educationLevel,
        'notificationsRequested': notificationsRequested,
        'notificationPermission': notificationPermission.name,
      };

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final rawPermission = requiredText(json, 'notificationPermission');
    final rawJurisdiction = json['jurisdictionId'];
    if (rawJurisdiction != null &&
        (rawJurisdiction is! String || !RegExp(r'^\d{10}$').hasMatch(rawJurisdiction))) {
      throw const FormatException('Invalid stored jurisdiction');
    }
    final oldSchool = requiredText(json, 'schoolId');
    final oldCampus = requiredText(json, 'campusId');
    final level = EducationLevel.parse(requiredText(json, 'educationLevel'));
    final migrated = oldSchool == 'preview-usc' && level == EducationLevel.college &&
      (oldCampus == 'preview-usc-talamban' || oldCampus == 'preview-usc-downtown');
    final knownUsc = (oldSchool == 'usc-preview' || migrated);
    final knownCtu = oldSchool == 'ctu-cebu-fixture';
    final knownActive = knownUsc && (oldCampus == 'usc-talamban' ||
      oldCampus == 'usc-downtown' || oldCampus == 'usc-south-higher-ed-v16') ||
      knownCtu && oldCampus == 'ctu-cebu-main';
    final schoolId = migrated ? 'usc-preview' : oldSchool;
    final campusId = migrated ? (oldCampus == 'preview-usc-talamban'
      ? 'usc-talamban' : 'usc-downtown') : oldCampus;
    return StudentProfile(
      schoolId: schoolId,
      schoolName: migrated ? 'University of San Carlos' : requiredText(json, 'schoolName'),
      campusId: campusId,
      campusName: migrated ? (oldCampus == 'preview-usc-talamban'
        ? 'Talamban' : 'Downtown') : requiredText(json, 'campusName'),
      city: requiredText(json, 'city'),
      latitude: (json['latitude'] is num && (json['latitude'] as num).isFinite &&
        (json['latitude'] as num) >= -90 && (json['latitude'] as num) <= 90 &&
        json['longitude'] is num && (json['longitude'] as num).isFinite &&
        (json['longitude'] as num) >= -180 && (json['longitude'] as num) <= 180)
        ? (json['latitude'] as num).toDouble() : null,
      longitude: (json['latitude'] is num && (json['latitude'] as num).isFinite &&
        (json['latitude'] as num) >= -90 && (json['latitude'] as num) <= 90 &&
        json['longitude'] is num && (json['longitude'] as num).isFinite &&
        (json['longitude'] as num) >= -180 && (json['longitude'] as num) <= 180)
        ? (json['longitude'] as num).toDouble() : null,
      educationLevel: level.id,
      jurisdictionId: knownActive ? '0730600000' : json['jurisdictionId'] as String?,
      schoolSector: knownActive ? (knownCtu ? SchoolSector.public : SchoolSector.private)
        : parseSchoolSector(json['schoolSector']),
      notificationsRequested: json['notificationsRequested'] == true,
      notificationPermission: NotificationPermissionState.values.firstWhere(
        (state) => state.name == rawPermission,
        orElse: () => throw const FormatException('Unknown notification permission'),
      ),
    );
  }
}
