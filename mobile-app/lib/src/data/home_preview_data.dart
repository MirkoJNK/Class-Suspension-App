import 'package:flutter/foundation.dart';
import '../domain/home_models.dart';
import '../domain/setup_selection.dart';
import '../domain/school.dart';
import 'home_data_source.dart';

/// Debug reference fixtures, not an authoritative production resolver.
/// Scope is fixed when the fixture is constructed, never derived from viewer.
enum PreviewGroup {
  status('Class status'), types('Announcement types'), targeting('School and LGU targeting'),
  time('Time and status logic'), feed('Feed and details'), schools('Multiple followed schools'),
  emergency('Emergency behavior'), recovery('Loading, errors and recovery'),
  setup('Onboarding and preferences');
  const PreviewGroup(this.label);
  final String label;
}

enum HomePreviewScenario {
  ongoing(PreviewGroup.status, 'No applicable notice', 'After 6 AM: ongoing by reference cutoff; no details link.'),
  suspended(PreviewGroup.status, 'Whole-day suspension', 'Matching school and level suspended; other profiles unaffected.'),
  partial(PreviewGroup.status, 'Partial suspension', 'Matching scope partially suspended until the fixture end.'),
  resumption(PreviewGroup.status, 'Suspension then resumption', 'Later applicable school resumption governs.'),
  allTypes(PreviewGroup.types, 'All six announcement types', 'All six visible for matching profile; latest resumption governs.'),
  ongoingWeather(PreviewGroup.types, 'Weather advisory and general notice',
      'Information does not decide class status.'),
  onlineAsync(PreviewGroup.types, 'Online asynchronous arrangement', 'Notice is visible; delivery-mode status mapping is policy pending.'),
  onlineSync(PreviewGroup.types, 'Online synchronous arrangement', 'Notice is visible; delivery-mode status mapping is policy pending.'),
  basicEducation(PreviewGroup.targeting, 'Basic Education — LGU', 'Four basic levels affected; College and Graduate excluded; wrong city and unknown sector excluded.'),
  basicSchool(PreviewGroup.targeting, 'Basic Education — school', 'Four basic levels at the target school; other school excluded.'),
  collegeOnly(PreviewGroup.targeting, 'College only', 'College affected; all other levels excluded.'),
  graduateOnly(PreviewGroup.targeting, 'Graduate only', 'Graduate affected; all other levels excluded.'),
  publicLguFull(PreviewGroup.targeting, 'Public schools only', 'Matching public College affected; private and unknown excluded.'),
  privateLguFull(PreviewGroup.targeting, 'Private schools only', 'Matching private College affected; public and unknown excluded.'),
  campusSubset(PreviewGroup.targeting, 'One campus and level', 'Only Main Campus College affected, not alternate campus.'),
  schoolWide(PreviewGroup.targeting, 'All campuses, selected levels', 'College and Graduate at target school affected.'),
  missingScope(PreviewGroup.targeting, 'Missing scope metadata', 'Incomplete school and LGU records must not match.'),
  waiting(PreviewGroup.time, '6 AM cutoff boundaries', '05:59:59 waiting; at and after 06:00 ongoing without matching notice.'),
  futureFull(PreviewGroup.time, 'Future-effective and unpublished', 'Published future notice visible; drafts/scheduled/future publication excluded.'),
  afternoon(PreviewGroup.time, 'Afternoon-only partial suspension', 'Reference fixture: matching scope partially suspended from 12:00 to 18:00.'),
  customWindow(PreviewGroup.time, 'Custom partial period', 'Reference fixture: matching scope partially suspended from 09:30 to 11:15.'),
  expiry(PreviewGroup.time, 'Start and end boundaries', '08:00 inclusive; 12:00 exclusive; expired notice retained in Feed.'),
  calendarDate(PreviewGroup.time, 'Calendar-day validity', 'Date-only applies through the Manila calendar date.'),
  lifecycle(PreviewGroup.time, 'Lifecycle exclusions', 'Cancelled, draft, scheduled, retracted and resolved records excluded by current frontend.'),
  schoolPolicy(PreviewGroup.time, 'Conflict — original SRS school precedence',
      'Reference only: school resumption wins over active LGU suspension.'),
  proposedPolicy(PreviewGroup.time, 'Conflict — proposed LGU precedence',
      'Reference only: active LGU suspension wins; after expiry school notice remains.'),
  lguExpired(PreviewGroup.time, 'LGU expiry and remaining school suspension',
      'Reference only: an independent school suspension remains after LGU expiry.'),
  scopeCorrection(PreviewGroup.time, 'Corrected audience scope', 'Current version targets College only; previous wider scope is not authoritative.'),
  unresolvedPolicy(PreviewGroup.time, 'Unresolved authority conflict',
      'Reference resolver refuses an unresolved same-authority conflict.'),
  feedLongArchive(PreviewGroup.feed, 'Large archive and long details',
      '80+ distinct records; search, filters, older notices and wrapping.'),
  feedNewArrivals(PreviewGroup.feed, 'New arrivals on refresh', 'A new record appears after repeated notice checks.'),
  noAnnouncements(PreviewGroup.feed, 'Empty Feed', 'No announcements; no fabricated detail link.'),
  multipleSchools(PreviewGroup.schools, 'Independent school outcomes',
      'Swipe between Main, Annex and public school; different notices and status.'),
  emergency(PreviewGroup.emergency, 'Active emergency and class suspension',
      'Matching banner and independent suspension; other school excluded. At midnight the current client expires the banner; SRS unresolved-lifetime policy is not implemented.'),
  waitingEmergency(PreviewGroup.emergency, 'Emergency before cutoff', 'Matching emergency banner; class status waiting.'),
  resolvedEmergency(PreviewGroup.emergency, 'Resolved emergency', 'Resolved record does not display a banner.'),
  offlineCached(PreviewGroup.recovery, 'Cached snapshot', 'Cached status and notices marked offline; no production cache write.'),
  totalFailure(PreviewGroup.recovery, 'Status and announcements unavailable',
      'Both requests fail; select unavailable weather separately to test all three services.'),
  statusOnly(PreviewGroup.recovery, 'Status succeeds, notices fail', 'Independent section error without a fabricated notice.'),
  slowLoading(PreviewGroup.recovery, 'Delayed response', 'Two-second simulated delay; switching rejects obsolete results.'),
  retryRecovery(PreviewGroup.recovery, 'Failed check then recovery', 'First status request fails; retry succeeds.'),
  preferences(PreviewGroup.setup, 'Existing onboarding and preferences',
      'Manual real UI review; no fake permission, account or reminder calls.');
  const HomePreviewScenario(this.group, this.displayName, this.expected);
  final PreviewGroup group;
  final String displayName, expected;
}

const previewBasicLevels = ['preschool', 'elementary', 'jhs', 'shs'];
const previewAllLevels = [...previewBasicLevels, 'college', 'graduate'];
const previewBothSectors = [SchoolSector.private, SchoolSector.public];
final previewDay = DateTime.utc(2026, 11, 26).subtract(const Duration(hours: 8));
DateTime previewAt(int hour, [int minute = 0, int second = 0]) =>
    previewDay.add(Duration(hours: hour, minutes: minute, seconds: second));
DateTime defaultPreviewTime(HomePreviewScenario scenario) =>
    scenario == HomePreviewScenario.waiting || scenario == HomePreviewScenario.waitingEmergency
      ? previewAt(5, 59, 59) : scenario == HomePreviewScenario.afternoon ? previewAt(14) : previewAt(10);

/// Ephemeral synthetic directory: the two campus IDs support every test level.
/// These are never persisted or added to the ordinary school directory.
StudentProfile previewStudent(String level, {String campus = 'qa-main',
    SchoolSector? sector = SchoolSector.private, String? cityId = '0730600000',
    bool otherSchool = false}) => StudentProfile(
  schoolId: otherSchool ? 'qa-other' : cityId == '0731300000' ? 'qa-mandaue' : 'qa-school',
  schoolName: otherSchool ? 'Test public school' : cityId == '0731300000' ? 'Test Mandaue school' : 'Test school',
  campusId: otherSchool ? 'qa-other-main' : cityId == '0731300000' ? 'qa-mandaue-main' : campus,
  campusName: campus == 'qa-annex' ? 'Annex' : 'Main Campus',
  city: cityId == '0730600000' ? 'Cebu City' : cityId == null ? 'Unknown city' : 'Mandaue City',
  jurisdictionId: cityId, schoolSector: sector, educationLevel: level,
  notificationsRequested: false, notificationPermission: NotificationPermissionState.notRequested);

final List<StudentProfile> previewComparisonProfiles = List.unmodifiable([
  for (final level in previewAllLevels) previewStudent(level),
  for (final level in previewAllLevels) previewStudent(level, sector: SchoolSector.public,
      otherSchool: true),
  previewStudent('college', campus: 'qa-annex'),
  previewStudent('jhs', campus: 'qa-annex'),
  previewStudent('jhs', cityId: '0731300000'),
  previewStudent('college', cityId: '0731300000'),
  previewStudent('jhs', sector: null),
  previewStudent('college', sector: null),
  previewStudent('jhs', cityId: null),
  previewStudent('college', cityId: null),
]);

StudentProfile defaultPreviewStudent(HomePreviewScenario scenario) =>
  previewStudent(scenario == HomePreviewScenario.basicEducation || scenario == HomePreviewScenario.basicSchool
    ? 'jhs' : scenario == HomePreviewScenario.graduateOnly ? 'graduate' : 'college',
    sector: scenario == HomePreviewScenario.publicLguFull ? SchoolSector.public : SchoolSector.private,
    otherSchool: scenario == HomePreviewScenario.publicLguFull);

String previewProfileLabel(StudentProfile p) => '${EducationLevel.parse(p.educationLevel).accessibleLabel} — '
  '${p.schoolSector?.name ?? 'unknown sector'}, ${p.city}, ${p.campusName}';

/// Independent expected assertions are listed in the scenario metadata and tests.
/// This pure resolver uses the actual client scope and time predicates. It is
/// deliberately unable to resolve unapproved delivery-mode or government ties.
HomeStatus resolvePreviewStatus(List<HomeNotice> notices, StudentProfile profile,
    DateTime now, {bool proposedLguPolicy = false, bool unresolved = false,
    bool cached = false}) {
  if (!kDebugMode) throw const HomeDataUnavailable('preview disabled');
  final applicable = notices.where((n) => n.appliesTo(profile) &&
    n.isClassStatusEvidence && !n.publishedAt.isAfter(now)).toList();
  final effective = applicable.where((n) => noticeCurrentlyEffective(n, now)).toList();
  final matching = effective.where((n) => !previewSupersededByResumption(n, applicable, profile, now,
    proposedLguPolicy: proposedLguPolicy)).toList();
  final school = matching.where((n) => n.issuerType == 'school').toList();
  final lgu = matching.where((n) => n.issuerType == 'lgu').toList();
  final candidates = proposedLguPolicy && lgu.any((n) => n.announcementType != AnnouncementType.resumption)
      ? lgu.where((n) => n.announcementType != AnnouncementType.resumption).toList()
      : school.isNotEmpty ? school : lgu;
  candidates.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  final cancelledBy = applicable.where((r) => effective.any((n) =>
    previewResumptionCancels(r, n, profile, now, proposedLguPolicy: proposedLguPolicy))).toList()
    ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  final winner = candidates.firstOrNull ?? cancelledBy.firstOrNull;
  final local = now.toUtc().add(const Duration(hours: 8));
  final ambiguous = candidates.length > 1 && (unresolved ||
    candidates[0].publishedAt == candidates[1].publishedAt ||
    (proposedLguPolicy && candidates.first.issuerType == 'lgu'));
  final state = ambiguous || winner?.arrangement == ClassArrangement.onlineAsynchronous ||
      winner?.arrangement == ClassArrangement.onlineSynchronous ? ClassState.unavailable :
    switch (winner?.announcementType) {
      AnnouncementType.classSuspension => ClassState.suspended,
      AnnouncementType.partialSuspension => ClassState.partial,
      AnnouncementType.resumption => ClassState.ongoing,
      _ => local.hour < 6 ? ClassState.waiting : ClassState.ongoing,
    };
  return HomeStatus(state: state, schoolId: profile.schoolId,
    campusId: profile.campusId, levelId: profile.educationLevel,
    issuer: winner?.issuer, checkedAt: now, updatedAt: winner?.updatedAt ?? winner?.publishedAt ?? now,
    announcementId: state == ClassState.unavailable ? null : winner?.id,
    effectiveStart: winner?.effectiveStart, effectiveEnd: winner?.effectiveEnd,
    effectivePeriodText: winner?.effectiveStartDate,
    affectedScope: winner?.affectedScope, deliveryMode: winner?.arrangement?.id,
    basis: state == ClassState.unavailable ? (ambiguous ? 'ambiguous_authority' : 'unsupported_arrangement') :
      state == ClassState.ongoing ? (winner?.announcementType == AnnouncementType.resumption ? 'Applicable published resumption' : 'No controlling suspension in the reference check') : null,
    cached: cached);
}


/// Only debug reference semantics; production state remains server-owned.
bool previewResumptionCancels(HomeNotice event, HomeNotice earlier,
    StudentProfile profile, DateTime now, {bool proposedLguPolicy = false}) {
  return kDebugMode && event.announcementType == AnnouncementType.resumption &&
    event.effectiveStart == null && event.effectiveEnd == null &&
    event.effectiveStartDate == null && event.effectiveEndDate == null &&
    event.arrangement == ClassArrangement.faceToFace && event.appliesTo(profile) &&
    earlier.appliesTo(profile) && (earlier.announcementType == AnnouncementType.classSuspension ||
      earlier.announcementType == AnnouncementType.partialSuspension) &&
    (earlier.arrangement == null || earlier.arrangement == ClassArrangement.fullSuspension) &&
    !event.publishedAt.isAfter(now) && event.publishedAt.isAfter(earlier.publishedAt) &&
    noticeCurrentlyEffective(earlier, event.publishedAt) &&
    (event.issuerOrganizationId == earlier.issuerOrganizationId ||
      (event.issuerType == 'school' && earlier.issuerType == 'lgu' && !proposedLguPolicy));
}

bool previewSupersededByResumption(HomeNotice earlier, List<HomeNotice> notices,
    StudentProfile profile, DateTime now, {bool proposedLguPolicy = false}) =>
  notices.any((event) => previewResumptionCancels(event, earlier, profile, now,
    proposedLguPolicy: proposedLguPolicy));

/// Independent legacy fixture oracle for automated regression tests. Never supplied to the resolver or the manual picker.
ClassState? previewExpectedState(HomePreviewScenario scenario, StudentProfile p, DateTime at) {
  final local = at.toUtc().add(const Duration(hours: 8));
  final baseline = local.hour < 6 ? ClassState.waiting : ClassState.ongoing;
  final day = !at.isBefore(previewAt(0)) && at.isBefore(previewAt(24));
  final school = p.schoolId == 'qa-school';
  final campus = school && p.campusId == 'qa-main';
  final lgu = p.jurisdictionId == '0730600000' && p.schoolSector != null;
  final college = p.educationLevel == 'college';
  final basic = previewBasicLevels.contains(p.educationLevel);
  bool active(bool included) => day && included && !at.isBefore(previewAt(4));
  switch (scenario) {
    case HomePreviewScenario.basicEducation: return active(lgu && basic) ? ClassState.suspended : baseline;
    case HomePreviewScenario.basicSchool: return active(school && basic) ? ClassState.suspended : baseline;
    case HomePreviewScenario.collegeOnly: return active(lgu && college) ? ClassState.suspended : baseline;
    case HomePreviewScenario.graduateOnly: return active(lgu && p.educationLevel == 'graduate') ? ClassState.suspended : baseline;
    case HomePreviewScenario.publicLguFull: return active(lgu && college && p.schoolSector == SchoolSector.public) ? ClassState.suspended : baseline;
    case HomePreviewScenario.privateLguFull: return active(lgu && college && p.schoolSector == SchoolSector.private) ? ClassState.suspended : baseline;
    case HomePreviewScenario.suspended:
    case HomePreviewScenario.campusSubset:
    case HomePreviewScenario.emergency: return active(campus && college) ? ClassState.suspended : baseline;
    case HomePreviewScenario.schoolWide: return active(school && (college || p.educationLevel == 'graduate')) ? ClassState.suspended : baseline;
    case HomePreviewScenario.partial: return active(campus && college) && !at.isBefore(previewAt(6)) && at.isBefore(previewAt(12)) ? ClassState.partial : baseline;
    case HomePreviewScenario.afternoon: return active(campus && college) && !at.isBefore(previewAt(12)) && at.isBefore(previewAt(18)) ? ClassState.partial : baseline;
    case HomePreviewScenario.customWindow: return active(campus && college) && !at.isBefore(previewAt(9,
        30)) && at.isBefore(previewAt(11, 15)) ? ClassState.partial : baseline;
    case HomePreviewScenario.expiry: return active(campus && college) && !at.isBefore(previewAt(8)) && at.isBefore(previewAt(12)) ? ClassState.partial : baseline;
    case HomePreviewScenario.calendarDate: return active(campus && college) ? ClassState.suspended : baseline;
    case HomePreviewScenario.waiting:
    case HomePreviewScenario.ongoing:
    case HomePreviewScenario.ongoingWeather:
    case HomePreviewScenario.waitingEmergency:
    case HomePreviewScenario.resolvedEmergency:
    case HomePreviewScenario.noAnnouncements:
    case HomePreviewScenario.missingScope:
    case HomePreviewScenario.lifecycle: return baseline;
    case HomePreviewScenario.totalFailure: return ClassState.unavailable;
    default: return null; // complex/manual cases retain explicit scenario description
  }
}

class HomePreviewDataSource implements HomeDataSource {
  HomePreviewDataSource(this.scenario, {DateTime Function()? clock, List<HomeNotice>? inputRecords})
    : _inputs = inputRecords == null ? null : List.unmodifiable(inputRecords),
      _clock = clock ?? (() => defaultPreviewTime(scenario));
  final HomePreviewScenario scenario;
  final DateTime Function() _clock;
  final List<HomeNotice>? _inputs;
  final Map<String, int> _attempts = {};
  final Set<String> _recoveredProfiles = {};
  int _noticeFetchCount = 0;
  String _key(StudentProfile p) => '${p.schoolId}|${p.campusId}|${p.educationLevel}';
  HomeStatus priorityStatus(StudentProfile profile) {
    if (!kDebugMode) throw const HomeDataUnavailable('preview disabled');
    if (scenario == HomePreviewScenario.totalFailure ||
        (scenario == HomePreviewScenario.retryRecovery && (_attempts[_key(profile)] ?? 0) <= 1)) {
      return const HomeStatus(state: ClassState.unavailable);
    }
    return resolvePreviewStatus(records(), profile, now,
      proposedLguPolicy: scenario == HomePreviewScenario.proposedPolicy,
      unresolved: scenario == HomePreviewScenario.unresolvedPolicy, cached: _isCached(profile));
  }
  DateTime get now => _clock();
  bool get _cached => scenario == HomePreviewScenario.offlineCached;
  bool _isCached(StudentProfile profile) => _cached && !_recoveredProfiles.contains(_key(profile));
  void retryProfile(StudentProfile profile) {
    if (_cached) _recoveredProfiles.add(_key(profile));
  }

  Future<void> _delay() async {
    if (!kDebugMode) throw const HomeDataUnavailable('preview disabled');
    await Future<void>.delayed(scenario == HomePreviewScenario.slowLoading
      ? const Duration(seconds: 2) : const Duration(milliseconds: 150));
  }

  HomeNotice _record(String id, AnnouncementType type, {bool lgu = false,
    List<String> levels = const ['college'], List<String> campuses = const ['qa-main'],
    List<String> schools = const ['qa-school'], CampusCoverage coverage = CampusCoverage.targeted,
    List<SchoolSector> sectors = previewBothSectors, String? jurisdiction = '0730600000',
    DateTime? start, DateTime? end, DateTime? published, String? date,
    NoticeLifecycle lifecycle = NoticeLifecycle.published, ClassArrangement? arrangement,
    String? title, String? message}) => HomeNotice(
      id: id, title: title ?? type.label, message: message ?? 'Read the applicable class and campus instructions.',
      issuer: lgu ? 'Test city authority' : 'Test school office',
      issuerOrganizationId: lgu ? 'qa-lgu' : schools.firstOrNull ?? 'qa-school',
      issuerType: lgu ? 'lgu' : 'school', jurisdictionId: lgu ? jurisdiction : null,
      schoolSectors: lgu ? sectors : const [], schoolIds: lgu ? const [] : schools,
      campusIds: lgu || coverage == CampusCoverage.all ? const [] : campuses,
      campusCoverage: lgu ? CampusCoverage.all : coverage, levelIds: levels,
      announcementType: type, arrangement: arrangement ?? (type == AnnouncementType.classSuspension
        ? ClassArrangement.fullSuspension : type == AnnouncementType.resumption ? ClassArrangement.faceToFace : null),
      lifecycle: lifecycle, sourceVersion: 'qa-1', publishedAt: published ?? previewAt(4),
      effectiveStart: date == null ? start ?? previewAt(0) : null,
      effectiveEnd: date == null ? end ?? previewAt(24) : null,
      effectiveStartDate: date, effectiveEndDate: date,
      affectedScope: '${lgu ? 'Cebu City' : 'Test school'}, ${levels.join(', ')}');

  /// Returns the same immutable-in-meaning records regardless of viewer.
  List<HomeNotice> records() {
    if (!kDebugMode) throw const HomeDataUnavailable('preview disabled');
    if (_inputs != null) return _inputs;
    const suspend = AnnouncementType.classSuspension;
    const partial = AnnouncementType.partialSuspension;
    const resume = AnnouncementType.resumption;
    const emergency = AnnouncementType.emergency;
    const general = AnnouncementType.generalNotice;
    const advisory = AnnouncementType.weatherAdvisory;
    switch (scenario) {
      case HomePreviewScenario.suspended: return [_record('ST-01', suspend)];
      case HomePreviewScenario.partial: return [_record('ST-02', partial,
          start: previewAt(6), end: previewAt(12))];
      case HomePreviewScenario.resumption: return [_record('ST-03-S', suspend),
          _record('ST-03-R', resume, published: previewAt(9))];
      case HomePreviewScenario.allTypes: return [
        _record('TY-01', suspend), _record('TY-02', partial, published: previewAt(5)),
        _record('TY-03', resume, published: previewAt(9)), _record('TY-04', emergency),
        _record('TY-05', advisory), _record('TY-06', general)];
      case HomePreviewScenario.ongoingWeather: return [_record('TY-07',
          advisory), _record('TY-08', general)];
      case HomePreviewScenario.onlineAsync: return [_record('TY-09', suspend,
          arrangement: ClassArrangement.onlineAsynchronous)];
      case HomePreviewScenario.onlineSync: return [_record('TY-10', suspend,
          arrangement: ClassArrangement.onlineSynchronous)];
      case HomePreviewScenario.basicEducation: return [_record('BE-01',
          suspend, lgu: true, levels: previewBasicLevels)];
      case HomePreviewScenario.basicSchool: return [_record('BE-02', suspend,
          levels: previewBasicLevels, coverage: CampusCoverage.all)];
      case HomePreviewScenario.collegeOnly: return [_record('TG-01', suspend, lgu: true)];
      case HomePreviewScenario.graduateOnly: return [_record('TG-02', suspend,
          lgu: true, levels: const ['graduate'])];
      case HomePreviewScenario.publicLguFull: return [_record('TG-03',
          suspend, lgu: true, sectors: const [SchoolSector.public])];
      case HomePreviewScenario.privateLguFull: return [_record('TG-04',
          suspend, lgu: true, sectors: const [SchoolSector.private])];
      case HomePreviewScenario.campusSubset: return [_record('TG-05', suspend)];
      case HomePreviewScenario.schoolWide: return [_record('TG-06', suspend,
          coverage: CampusCoverage.all, levels: const ['college', 'graduate'])];
      case HomePreviewScenario.missingScope: return [_record('TG-07', suspend,
          schools: const []), _record('TG-08', suspend, lgu: true, jurisdiction: null),
          _record('TG-09', suspend, levels: const [])];
      case HomePreviewScenario.futureFull: return [_record('TM-01', suspend,
          start: previewAt(24), end: previewAt(48)), _record('TM-02',
          suspend, published: previewAt(23)), _record('TM-03', suspend,
          lifecycle: NoticeLifecycle.draft)];
      case HomePreviewScenario.afternoon: return [_record('TM-PM', partial,
          start: previewAt(12), end: previewAt(18))];
      case HomePreviewScenario.customWindow: return [_record('TM-CUSTOM',
          partial, start: previewAt(9, 30), end: previewAt(11, 15))];
      case HomePreviewScenario.expiry: return [_record('TM-04', partial,
          start: previewAt(8), end: previewAt(12))];
      case HomePreviewScenario.calendarDate: return [_record('TM-05', suspend, date: '2026-11-26')];
      case HomePreviewScenario.lifecycle: return [for (final life in NoticeLifecycle.values.where((l) => l != NoticeLifecycle.published)) _record('LC-${life.name}', life == NoticeLifecycle.resolved ? emergency : suspend, lifecycle: life)];
      case HomePreviewScenario.schoolPolicy:
      case HomePreviewScenario.proposedPolicy: return [_record('CF-01',
          suspend, lgu: true, end: previewAt(12)), _record('CF-02', resume,
          published: previewAt(9))];
      case HomePreviewScenario.lguExpired: return [_record('CF-05', suspend,
          lgu: true, end: previewAt(8)), _record('CF-06', suspend, start: previewAt(6))];
      case HomePreviewScenario.scopeCorrection: return [_record('TM-06',
          suspend, levels: const ['college'], published: previewAt(9),
          title: 'Corrected College-only suspension')];
      case HomePreviewScenario.unresolvedPolicy: return [_record('CF-03',
          suspend, lgu: true), _record('CF-04', suspend, lgu: true)];
      case HomePreviewScenario.feedLongArchive:
      case HomePreviewScenario.feedNewArrivals: return [
        if (scenario == HomePreviewScenario.feedNewArrivals && _noticeFetchCount >= 3) _record('FD-new',
            general, published: previewAt(9), title: 'New campus update'),
        _record('FD-long', general, title: 'Long campus message', message: List.filled(12,
            'Read the campus instructions carefully. Check the relevant education level and effective date.').join('\n\n')),
        for (int i = 0; i < 80; i++) _record('FD-$i', i % 3 == 0 ? suspend : general, title: 'Campus archive ${i+1}', published: previewAt(0).subtract(Duration(hours:i+24)), start: previewAt(-48), end: previewAt(0))];
      case HomePreviewScenario.multipleSchools: return [
        _record('MS-01', suspend), _record('MS-02', partial, campuses: const ['qa-annex']),
        _record('MS-03', emergency, campuses: const ['qa-annex']),
        _record('MS-04', general, schools: const ['qa-other'], campuses: const ['qa-other-main'])];
      case HomePreviewScenario.emergency: return [_record('EM-01', emergency),
          _record('EM-02', suspend), _record('EM-05', general)];
      case HomePreviewScenario.waitingEmergency: return [_record('EM-03', emergency)];
      case HomePreviewScenario.resolvedEmergency: return [_record('EM-04',
          emergency, lifecycle: NoticeLifecycle.resolved)];
      case HomePreviewScenario.offlineCached: return [_record('RC-01', suspend)];
      default: return [];
    }
  }

  @override
  Future<HomeStatus> status(StudentProfile profile) async {
    final key = _key(profile);
    final attempt = (_attempts[key] ?? 0) + 1;
    _attempts[key] = attempt;
    await _delay();
    if (scenario == HomePreviewScenario.totalFailure ||
        (scenario == HomePreviewScenario.retryRecovery && attempt == 1)) {
      throw const HomeDataUnavailable('status');
    }
    return resolvePreviewStatus(records(), profile, _isCached(profile) ? now.subtract(const Duration(hours: 2)) : now,
      proposedLguPolicy: scenario == HomePreviewScenario.proposedPolicy,
      unresolved: scenario == HomePreviewScenario.unresolvedPolicy, cached: _isCached(profile));
  }
  @override
  Future<List<HomeNotice>> notices(StudentProfile profile) async {
    _noticeFetchCount++;
    await _delay();
    if (scenario == HomePreviewScenario.totalFailure || scenario == HomePreviewScenario.statusOnly) {
      throw const HomeDataUnavailable('announcements');
    }
    final cached = _isCached(profile);
    final checked = cached ? now.subtract(const Duration(hours: 2)) : now;
    return records().where((n) => n.appliesTo(profile) && !n.publishedAt.isAfter(checked))
      .map((n) => cached ? n.asCached() : n).toList();
  }
  @override
  Future<HomeWeather> weather(StudentProfile profile) async {
    await _delay();
    if (scenario == HomePreviewScenario.totalFailure) throw const HomeDataUnavailable('weather');
    return HomeWeather(condition: WeatherCondition.partlyCloudy, description: 'Partly cloudy',
      celsius: 28, city: profile.city, provider: 'Weather service', updatedAt: now,
          cached: _isCached(profile));
  }
}
