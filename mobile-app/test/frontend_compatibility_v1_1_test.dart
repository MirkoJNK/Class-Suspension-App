import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/domain/settings_models.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/data/preview_school_catalog.dart';
import 'package:ready_to_go/src/data/home_preview_data.dart';
import 'package:ready_to_go/src/features/feed/feed_query.dart';
import 'package:ready_to_go/src/features/announcements/announcement_details_screen.dart';

const privateCollege = StudentProfile(
  schoolId: 'usc-preview', schoolName: 'University of San Carlos',
  campusId: 'usc-talamban', campusName: 'Talamban', city: 'Cebu City',
  jurisdictionId: '0730600000', schoolSector: SchoolSector.private,
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested,
);
const publicCollege = StudentProfile(
  schoolId: 'ctu-cebu-fixture', schoolName: 'Cebu Technological University',
  campusId: 'ctu-cebu-main', campusName: 'Main Campus', city: 'Cebu City',
  jurisdictionId: '0730600000', schoolSector: SchoolSector.public,
  educationLevel: 'college', notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested,
);
final fixedNow = DateTime.utc(2026, 11, 26, 7);

HomeNotice lgu(AnnouncementType type, {String id = 'lgu-1',
  ClassArrangement? arrangement, List<SchoolSector> sectors = const [SchoolSector.private],
  List<String> levels = const ['college'], String jurisdiction = '0730600000',
  NoticeLifecycle lifecycle = NoticeLifecycle.published}) => HomeNotice(
  id: id, title: 'Fictional local policy notice', issuer: 'Cebu City Government',
  issuerOrganizationId: 'lgu-dev-cebu', issuerType: 'lgu',
  jurisdictionId: jurisdiction, schoolSectors: sectors,
  announcementType: type, arrangement: arrangement,
  lifecycle: lifecycle, sourceVersion: 'preview-v1.1',
  publishedAt: fixedNow, message: 'Entire original message',
  levelIds: levels, campusCoverage: CampusCoverage.all,
);

void main() {
  test('all six education levels roundtrip and preserve old IDs', () {
    expect(EducationLevel.values.map((e) => e.id).toList(),
      ['preschool', 'elementary', 'jhs', 'shs', 'college', 'graduate']);
    for (final level in EducationLevel.values) {
      expect(EducationLevel.parse(level.id), level);
    }
    expect(EducationLevel.parse('shs'), EducationLevel.seniorHigh);
    expect(EducationLevel.parse('college'), EducationLevel.college);
  });

  test('directory parser rejects invalid/unknown sector and PSGC', () {
    expect(() => School.fromJson({
      'id': 'new', 'name': 'Test', 'schoolSector': 'unknown',
      'campuses': [],
    }), throwsFormatException);
    expect(() => Campus.fromJson({
      'id': 'new', 'name': 'Test', 'city': 'Cebu City',
      'jurisdictionId': 730600000, 'levels': ['college'],
    }), throwsFormatException);
    expect(Campus.fromJson({
      'id': 'new', 'name': 'Test', 'city': 'Cebu City',
      'jurisdictionId': '0730600000', 'levels': ['graduate'],
    }).jurisdictionId, '0730600000');
  });

  test('fresh USC/CTU offerings and sector are exact', () {
    final usc = PreviewSchoolCatalog.schools[0];
    final ctu = PreviewSchoolCatalog.schools[1];
    expect(usc.campuses.length, 3);
    expect(usc.campuses.map((c) => c.id),
      ['usc-talamban', 'usc-downtown', 'usc-south-higher-ed-v16']);
    expect(usc.campuses.every((c) =>
      c.levels.length == 2 && c.levels.contains(EducationLevel.graduate)), true);
    expect(ctu.campuses.single.name, 'Main Campus');
    expect(ctu.sector, SchoolSector.public);
  });

  test('known old College campus safely migrates, North/South do not', () {
    Map<String, dynamic> old(String campus, String level) => {
      ...privateCollege.toJson(), 'schoolId': 'preview-usc',
      'campusId': campus, 'campusName': 'Old fixture',
      'educationLevel': level,
    }..remove('schoolSector')..remove('jurisdictionId');
    final migrated = StudentProfile.fromJson(old('preview-usc-talamban', 'college'));
    expect(migrated.schoolId, 'usc-preview');
    expect(migrated.campusId, 'usc-talamban');
    expect(migrated.schoolSector, SchoolSector.private);
    expect(migrated.jurisdictionId, '0730600000');
    expect(StudentProfile.fromJson(migrated.toJson()).toJson(), migrated.toJson());
    final south = StudentProfile.fromJson(old('preview-usc-south', 'college'));
    expect(south.campusId, 'preview-usc-south');
    expect(PreviewSchoolCatalog.isSelectable(south.schoolId, south.campusId,
      south.educationLevel), false);
    final north = StudentProfile.fromJson(old('preview-usc-north', 'jhs'));
    expect(north.campusId, 'preview-usc-north');
  });

  test('settings activeId follows safe migrated ID without resetting preferences', () {
    final raw = {
      'version': 1,
      'activeId': 'preview-usc\u001fpreview-usc-downtown\u001fcollege',
      'follows': [
        {...privateCollege.toJson(), 'schoolId': 'preview-usc',
          'campusId': 'preview-usc-downtown'},
      ],
      'preferences': SettingsPreferences().toJson(),
    };
    final migrated = SettingsSnapshot.fromJson(raw);
    expect(migrated.activeFollow!.campusId, 'usc-downtown');
    expect(SettingsSnapshot.fromJson(migrated.toJson()).toJson(), migrated.toJson());
  });

  test('six structured types parse, label, and cache roundtrip', () {
    for (final type in AnnouncementType.values) {
      final n = lgu(type,
        arrangement: type == AnnouncementType.classSuspension
          ? ClassArrangement.onlineAsynchronous
          : type == AnnouncementType.resumption
            ? ClassArrangement.faceToFace : null);
      final restored = HomeNotice.fromCacheJson(n.toCacheJson());
      expect(restored.announcementType, type);
      expect(restored.typeLabel, type.label);
      expect(restored.schoolSectors, [SchoolSector.private]);
      expect(restored.jurisdictionId, '0730600000');
      expect(restored.cached, true);
      expect(restored.arrangement, n.arrangement);
    }
  });

  test('modern unknown type and invalid arrangement are rejected', () {
    final old = lgu(AnnouncementType.classSuspension).toCacheJson();
    expect(() => HomeNotice.fromCacheJson({...old, 'announcementType': 'flood'}),
      throwsFormatException);
    expect(() => HomeNotice.fromCacheJson({...old,
      'arrangement': 'face_to_face'}), throwsFormatException);
    final advisory = lgu(AnnouncementType.weatherAdvisory).toCacheJson();
    expect(() => HomeNotice.fromCacheJson({...advisory,
      'arrangement': 'full_suspension'}), throwsFormatException);
  });

  test('legacy advisory and schedule change retain their category', () {
    for (final category in [NoticeCategory.advisory,
      NoticeCategory.campusClosure, NoticeCategory.scheduleChange]) {
      final old = HomeNotice(id: category.name, title: 'Legacy title',
        issuer: 'Campus office', publishedAt: fixedNow, message: 'Legacy body',
        category: category, classMode: 'Face-to-face',
        schoolIds: const ['usc-preview'], campusIds: const ['usc-talamban'],
        campusCoverage: CampusCoverage.targeted);
      final back = HomeNotice.fromCacheJson(old.toCacheJson());
      expect(back.category, category);
      expect(back.announcementType, isNull);
      expect(back.arrangement, isNull);
      expect(back.classMode, 'Face-to-face');
    }
  });

  test('LGU audience matches sector, PSGC and education level, not name', () {
    expect(lgu(AnnouncementType.classSuspension).appliesTo(privateCollege), true);
    expect(lgu(AnnouncementType.classSuspension).appliesTo(publicCollege), false);
    expect(lgu(AnnouncementType.classSuspension,
      sectors: [SchoolSector.public]).appliesTo(publicCollege), true);
    expect(lgu(AnnouncementType.classSuspension,
      levels: ['jhs']).appliesTo(privateCollege), false);
    expect(lgu(AnnouncementType.classSuspension,
      jurisdiction: '0731300000').appliesTo(privateCollege), false);
    final unknown = StudentProfile(
      schoolId: privateCollege.schoolId, schoolName: privateCollege.schoolName,
      campusId: privateCollege.campusId, campusName: privateCollege.campusName,
      city: privateCollege.city, educationLevel: 'college',
      notificationPermission: NotificationPermissionState.notRequested,
      notificationsRequested: false);
    expect(lgu(AnnouncementType.classSuspension).appliesTo(unknown), false);
  });

  test('legacy notice without school/level is preserved but not treated as all students', () {
    final legacy = HomeNotice(id: 'legacy', title: 'Old advisory',
      issuer: 'Unknown issuer', publishedAt: fixedNow,
      message: 'Historical content', campusIds: const ['usc-talamban']);
    expect(legacy.appliesTo(privateCollege), false);
    expect(HomeNotice.fromCacheJson(legacy.toCacheJson()).title, 'Old advisory');
  });

  test('modern missing publication state is not considered published', () {
    final unclear = HomeNotice(id: 'unclear', title: 'Notice',
      issuer: 'Campus office', issuerOrganizationId: 'usc-preview',
      issuerType: 'school', announcementType: AnnouncementType.generalNotice,
      message: 'No official publication proof', publishedAt: fixedNow,
      schoolIds: const ['usc-preview'], campusIds: const ['usc-talamban'],
      campusCoverage: CampusCoverage.targeted, levelIds: const ['college']);
    expect(unclear.appliesTo(privateCollege), false);
  });

  test('scheduled publication, cancelled and resolved excluded from current', () {
    for (final lifecycle in [NoticeLifecycle.draft,
      NoticeLifecycle.scheduled, NoticeLifecycle.cancelled,
      NoticeLifecycle.retracted, NoticeLifecycle.resolved]) {
      expect(lgu(AnnouncementType.classSuspension,
        lifecycle: lifecycle).appliesTo(privateCollege), false);
    }
  });

  test('Feed class updates include Resumption without calling it suspension', () {
    final suspended = lgu(AnnouncementType.classSuspension);
    final resumed = lgu(AnnouncementType.resumption, id: 'resumed',
      arrangement: ClassArrangement.faceToFace);
    final weather = lgu(AnnouncementType.weatherAdvisory, id: 'weather');
    final items = [suspended, resumed, weather];
    final updates = filterFeedArchive(items, privateCollege,
      const FeedQuery(category: FeedCategory.suspensions));
    expect(updates.map((n) => n.id).toSet(), {'lgu-1', 'resumed'});
    expect(FeedCategory.suspensions.label, 'Class updates');
    expect(filterFeedArchive(items, privateCollege,
      const FeedQuery(category: FeedCategory.other)).single.id, 'weather');
    expect(feedMatchesNotice(weather, const FeedQuery(search: 'Weather advisory')), true);
  });

  test('Details report original level scope without repeating campus pairs', () {
    final n = lgu(AnnouncementType.classSuspension,
      arrangement: ClassArrangement.onlineAsynchronous,
      levels: ['graduate', 'college']);
    final rows = noticeScopeRows(n, privateCollege);
    expect(rows.firstWhere((r) => r.label == 'Education levels').value,
      'College, Graduate');
    expect(rows.firstWhere((r) => r.label == 'Class arrangement').value,
      'Online asynchronous');
    expect(rows.any((r) => r.value.contains('Talamban /')), false);
  });

  test('Weather advisory and emergency never change an explicit ongoing/waiting hero', () async {
    final weather = HomePreviewDataSource(HomePreviewScenario.ongoingWeather,
      clock: () => fixedNow);
    final status = await weather.status(previewStudent('college'));
    final items = await weather.notices(previewStudent('college'));
    expect(status.state, ClassState.ongoing);
    expect(items.any((n) => n.announcementType == AnnouncementType.weatherAdvisory &&
      n.appliesTo(previewStudent('college'))), true);
    final emergency = HomePreviewDataSource(HomePreviewScenario.waitingEmergency,
      clock: () => previewAt(5, 59, 59));
    expect((await emergency.status(previewStudent('college'))).state, ClassState.waiting);
    expect(activeEmergency(await emergency.notices(previewStudent('college')),
      previewStudent('college'), previewAt(5, 59, 59)), isNotNull);
  });

  test('LGU matching preview status is explicitly scoped and linked', () async {
    final privateSource = HomePreviewDataSource(HomePreviewScenario.privateLguFull,
      clock: () => fixedNow);
    final status = await privateSource.status(privateCollege);
    final notices = await privateSource.notices(privateCollege);
    expect(status.state, ClassState.suspended);
    expect(notices.where((n) => n.id == status.announcementId).single.appliesTo(privateCollege), true);
    expect(notices.where((n) => n.id == status.announcementId).single.appliesTo(publicCollege), false);
    final publicSource = HomePreviewDataSource(HomePreviewScenario.publicLguFull,
      clock: () => fixedNow);
    expect((await publicSource.status(publicCollege)).state, ClassState.suspended);
    expect((await publicSource.status(privateCollege)).state, ClassState.ongoing);
  });

  test('unapproved online mappings fail closed; resumption/future do not force suspension', () async {
    for (final scenario in [HomePreviewScenario.onlineAsync,
      HomePreviewScenario.onlineSync, HomePreviewScenario.resumption,
      HomePreviewScenario.futureFull]) {
      final source = HomePreviewDataSource(scenario, clock: () => fixedNow);
      final p = previewStudent('college');
      final online = scenario == HomePreviewScenario.onlineAsync || scenario == HomePreviewScenario.onlineSync;
      expect((await source.status(p)).state, online ? ClassState.unavailable : ClassState.ongoing);
      final notices = await source.notices(p);
      expect(notices.where((n) => n.announcementType != null).isNotEmpty, true);
      expect(notices.first.announcementType == AnnouncementType.classSuspension ||
        notices.first.announcementType == AnnouncementType.resumption, true);
    }
  });

  test('all six types are in Feed, without changing class hero', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.allTypes,
      clock: () => fixedNow);
    final p = previewStudent('college');
    expect((await source.status(p)).state, ClassState.ongoing);
    final notices = await source.notices(p);
    final filtered = filterFeedArchive(notices, p,
      const FeedQuery());
    final modern = filtered.where((n) => n.announcementType != null);
    expect(modern.map((n) => n.announcementType).toSet(),
      AnnouncementType.values.toSet());
  });
}
