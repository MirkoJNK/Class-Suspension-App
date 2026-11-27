import 'package:flutter/foundation.dart';
import '../domain/home_models.dart';
import '../domain/school.dart';
import '../domain/settings_models.dart';
import '../domain/setup_selection.dart';
import 'preview_school_catalog.dart';
import 'home_preview_data.dart';

/// Only canonical, selectable debug directory records may enrich older fixtures.
StudentProfile previewDirectoryProfile(StudentProfile profile) {
  if (!kDebugMode) return profile;
  for (final school in PreviewSchoolCatalog.schools) {
    if (school.id != profile.schoolId) continue;
    for (final campus in school.campuses) {
      if (campus.id == profile.campusId && campus.active &&
          campus.levels.any((level) => level.id == profile.educationLevel)) {
        return FollowedCampus.fromDirectory(school, campus,
          EducationLevel.parse(profile.educationLevel)).asProfile(profile);
      }
    }
  }
  return profile;
}

/// Stable partition only. Neither membership nor saved order is mutated.
List<FollowedCampus> rankFollows(List<FollowedCampus> follows,
    Map<String, HomeStatus> statuses, DateTime now) {
  bool suspended(FollowedCampus f) {
    final s = statuses[f.id];
    return s != null && !s.cached && s.schoolId == f.schoolId &&
      s.campusId == f.campusId && s.levelId == f.educationLevel &&
      s.checkedAt != null && !s.checkedAt!.isAfter(now.add(const Duration(minutes: 5))) &&
      manilaCalendarDate(s.checkedAt!) == manilaCalendarDate(now) &&
      (s.state == ClassState.suspended || s.state == ClassState.partial);
  }
  return [ ...follows.where(suspended), ...follows.where((f) => !suspended(f)) ];
}

/// User-selected fixture input. The viewer never changes the frozen audience.
class PreviewAudience {
  PreviewAudience({required this.target, required this.lgu,
    required List<String> levels, required List<SchoolSector> sectors,
    this.allCampuses = false, this.lguJurisdiction, this.lguCity}) : levels = List.unmodifiable(levels),
      sectors = List.unmodifiable(sectors);
  final StudentProfile target;
  final bool lgu, allCampuses;
  final String? lguJurisdiction, lguCity;
  final List<String> levels;
  final List<SchoolSector> sectors;

  HomeNotice notice(String id, AnnouncementType type, DateTime published,
      {DateTime? start, DateTime? end, String? title, String? message}) {
    if (!kDebugMode) throw StateError('Preview disabled');
    final city = lguCity ?? target.city;
    final jurisdiction = lguJurisdiction ?? target.jurisdictionId;
    final scope = lgu ? city : allCampuses ? target.schoolName : target.campusName;
    return HomeNotice.fromJson({
      'official': true, 'id': id, 'announcementType': type.id,
      'title': title ?? type.label, 'message': message ?? 'Sample notice for the selected audience.',
      'issuer': lgu ? '$city test LGU' : target.schoolName,
      'issuerOrganizationId': lgu ? 'preview-lgu-$jurisdiction' : target.schoolId,
      'issuerType': lgu ? 'lgu' : 'school', 'jurisdictionId': lgu ? jurisdiction : null,
      'schoolSectors': lgu ? sectors.map((s) => s.name).toList() : <String>[],
      'schoolIds': lgu ? <String>[] : [target.schoolId],
      'campusCoverage': lgu || allCampuses ? 'all' : 'targeted',
      'campusIds': lgu || allCampuses ? <String>[] : [target.campusId],
      'levelIds': levels, 'lifecycle': 'published', 'sourceVersion': 'preview-124',
      'publishedAt': published.toUtc().toIso8601String(),
      'effectiveStart': start?.toUtc().toIso8601String(),
      'effectiveEnd': end?.toUtc().toIso8601String(),
      'arrangement': type == AnnouncementType.classSuspension ? 'full_suspension' :
        type == AnnouncementType.resumption ? 'face_to_face' : null,
      'affectedScope': '$scope, ${levels.join(', ')}',
    });
  }
}

List<HomeNotice> previewTimeline(PreviewAudience a) => [
  a.notice('timeline-full', AnnouncementType.classSuspension, previewAt(4),
      start: previewAt(0), end: previewAt(24)),
  a.notice('timeline-resume', AnnouncementType.resumption, previewAt(9)),
  a.notice('timeline-partial', AnnouncementType.partialSuspension, previewAt(11),
      start: previewAt(12), end: previewAt(15)),
  a.notice('timeline-emergency', AnnouncementType.emergency, previewAt(7),
      start: previewAt(7), end: previewAt(8)),
  a.notice('timeline-weather', AnnouncementType.weatherAdvisory, previewAt(5)),
  a.notice('timeline-general', AnnouncementType.generalNotice, previewAt(6)),
  for (int i = 1; i <= 80; i++) a.notice('archive-$i', AnnouncementType.generalNotice,
      previewAt(0).subtract(Duration(days:i)), title: 'Campus update $i'),
];
