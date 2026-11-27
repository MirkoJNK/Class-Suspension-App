import '../domain/setup_selection.dart';
import 'school.dart';

/// Home's client-visible states. Eligibility and precedence must be resolved
/// by the trusted official backend, never guessed from weather or a blank feed.
enum ClassState { ongoing, suspended, partial, waiting, unavailable }
enum WeatherCondition { sunny, partlyCloudy, cloudy, rainy, heavyRain,
    storm, windy, nightClear, unknown }

enum LoadPhase { loading, ready, empty, error, offline }

DateTime parseAuthoritativeTime(Object? value, String name) {
  if (value is! String ||
      !RegExp(r'(Z|[+-]\d\d:\d\d)$', caseSensitive: false).hasMatch(value)) {
    throw FormatException('Missing timezone-aware $name');
  }
  return DateTime.parse(value);
}

String requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing $key');
  }
  return value.trim();
}

String? optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) throw FormatException('Invalid $key');
  return value.trim().isEmpty ? null : value.trim();
}

List<String> stringList(Object? value) {
  if (value == null) return const [];
  if (value is! List || value.any((e) => e is! String)) {
    throw const FormatException('Invalid scope list');
  }
  return List<String>.unmodifiable(value.cast<String>());
}

class HomeStatus {
  const HomeStatus({required this.state, this.issuer, this.checkedAt,
    this.updatedAt, this.effectiveStart, this.effectiveEnd,
    this.effectivePeriodText,
    this.schoolId, this.campusId, this.levelId, this.deliveryMode,
    this.affectedScope, this.basis, this.announcementId, this.cached = false});

  final ClassState state;
  final String? schoolId, campusId, levelId, deliveryMode;
  final String? issuer;
  final DateTime? checkedAt;
  final DateTime? updatedAt;
  final DateTime? effectiveStart;
  final DateTime? effectiveEnd;
  /// Optional complete wording supplied by the authorized resolver when the
  /// official notice gives only a date or imprecise period (no exact times).
  /// Never derive a clock time from phrases such as 'morning only'.
  final String? effectivePeriodText;
  final String? affectedScope;
  final String? basis;
  final String? announcementId;
  final bool cached;

  HomeStatus asCached() => HomeStatus(state: state, issuer: issuer,
    schoolId: schoolId, campusId: campusId, levelId: levelId,
    deliveryMode: deliveryMode, checkedAt: checkedAt, updatedAt: updatedAt,
        effectiveStart: effectiveStart,
    effectiveEnd: effectiveEnd, effectivePeriodText: effectivePeriodText,
    affectedScope: affectedScope,
    basis: basis, announcementId: announcementId, cached: true);

  String get title {
    switch (state) {
      case ClassState.ongoing: return 'Classes ongoing';
      case ClassState.suspended: return 'Classes suspended';
      case ClassState.partial: return 'Partially suspended';
      case ClassState.waiting: return 'Waiting for announcement';
      case ClassState.unavailable: return 'Status unavailable';
    }
  }

  factory HomeStatus.fromJson(Map<String, dynamic> json) {
    // A service contract alone does not prove the real-world publisher.
    // The API base must be an authorized backend with server-side resolver,
    // source verification and authorization. Fail closed on incomplete data.
    if (json['official'] != true || json['resolverApproved'] != true) {
      throw const FormatException('Response has no approved resolver evidence');
    }
    final state = ClassState.values.firstWhere(
      (s) => s.name == json['state'],
      orElse: () => throw const FormatException('Unsupported class state'));
    if (state == ClassState.unavailable) {
      throw const FormatException('Unavailable is not an authoritative result');
    }
    final issuer = requiredString(json, 'issuer');
    final checkedAt = parseAuthoritativeTime(json['checkedAt'], 'checkedAt');
    final updatedAt = parseAuthoritativeTime(json['updatedAt'], 'updatedAt');
    final affected = optionalString(json, 'affectedScope');
    if (state == ClassState.ongoing && optionalString(json, 'basis') == null) {
      throw const FormatException('Ongoing requires a documented resolver basis');
    }
    if ((state == ClassState.partial || state == ClassState.suspended) && affected == null) {
      throw const FormatException('Affected scope is required');
    }
    final effectiveStart = json['effectiveStart'] == null ? null
      : parseAuthoritativeTime(json['effectiveStart'], 'effectiveStart');
    final effectiveEnd = json['effectiveEnd'] == null ? null
      : parseAuthoritativeTime(json['effectiveEnd'], 'effectiveEnd');
    if (effectiveStart != null && effectiveEnd != null &&
        effectiveEnd.isBefore(effectiveStart)) {
      throw const FormatException('Effective end precedes start');
    }
    return HomeStatus(state: state, issuer: issuer, checkedAt: checkedAt,
      schoolId: requiredString(json, 'schoolId'),
      campusId: requiredString(json, 'campusId'),
      levelId: requiredString(json, 'levelId'),
      deliveryMode: optionalString(json, 'deliveryMode'),
      updatedAt: updatedAt,
      effectiveStart: effectiveStart, effectiveEnd: effectiveEnd,
      effectivePeriodText: optionalString(json, 'effectivePeriodText'),
      affectedScope: affected, basis: optionalString(json, 'basis'),
      announcementId: optionalString(json, 'announcementId'));
  }

  Map<String, dynamic> toCacheJson() => {
    'state': state.name, 'issuer': issuer,
    'schoolId': schoolId, 'campusId': campusId, 'levelId': levelId,
    'deliveryMode': deliveryMode,
    'checkedAt': checkedAt?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(), 'effectiveStart': effectiveStart?.toIso8601String(),
    'effectiveEnd': effectiveEnd?.toIso8601String(),
    'effectivePeriodText': effectivePeriodText, 'affectedScope': affectedScope,
    'basis': basis, 'announcementId': announcementId,
  };

  factory HomeStatus.fromCacheJson(Map<String, dynamic> json) =>
    HomeStatus(state: ClassState.values.firstWhere((s) => s.name == json['state']),
      issuer: json['issuer'] as String?,
      schoolId: json['schoolId'] as String?, campusId: json['campusId'] as String?,
      levelId: json['levelId'] as String?,
      deliveryMode: json['deliveryMode'] as String?,
      checkedAt: json['checkedAt'] == null ? null : DateTime.parse(json['checkedAt'] as String),
      updatedAt: json['updatedAt'] == null ? null : DateTime.parse(json['updatedAt'] as String),
      effectiveStart: json['effectiveStart'] == null ? null : DateTime.parse(json['effectiveStart'] as String),
      effectiveEnd: json['effectiveEnd'] == null ? null : DateTime.parse(json['effectiveEnd'] as String),
      effectivePeriodText: json['effectivePeriodText'] as String?,
      affectedScope: json['affectedScope'] as String?, basis: json['basis'] as String?,
      announcementId: json['announcementId'] as String?, cached: true);
}

/// Explicit campus authority, not guessed from number of IDs or an empty list.
/// Older records with campusIds are targeted; older empty scope is unknown.
enum CampusCoverage { unspecified, targeted, all }

/// Older cached categories are retained exactly rather than rewritten.
enum NoticeCategory { classSuspension, advisory, emergency, campusClosure, scheduleChange }

/// Frontend contract for the five *structured* Admin v1.7 notice types.
/// Does not establish actual government authority or class-status precedence.
enum AnnouncementType {
  classSuspension('class_suspension', 'Class suspension'),
  partialSuspension('partial_suspension', 'Partial suspension'),
  resumption('resumption', 'Resumption'),
  emergency('emergency', 'Emergency'),
  weatherAdvisory('weather_advisory', 'Weather advisory'),
  generalNotice('general_notice', 'General notice');
  const AnnouncementType(this.id, this.label);
  final String id, label;

  static AnnouncementType? parse(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) throw const FormatException('Invalid announcement type');
    for (final type in values) {
      if (type.id == raw) return type;
    }
    throw const FormatException('Unsupported announcement type');
  }
}

enum ClassArrangement {
  fullSuspension('full_suspension', 'Full suspension'),
  onlineAsynchronous('online_asynchronous', 'Online asynchronous'),
  onlineSynchronous('online_synchronous', 'Online synchronous'),
  faceToFace('face_to_face', 'Face-to-face');
  const ClassArrangement(this.id, this.label);
  final String id, label;

  static ClassArrangement? parse(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) throw const FormatException('Invalid class arrangement');
    for (final arrangement in values) {
      if (arrangement.id == raw) return arrangement;
    }
    throw const FormatException('Unsupported class arrangement');
  }
}

enum NoticeLifecycle { published, scheduled, draft, cancelled, retracted, resolved }

NoticeLifecycle? parseNoticeLifecycle(Object? raw) {
  if (raw == null) return null;
  if (raw is! String) throw const FormatException('Invalid lifecycle');
  for (final lifecycle in NoticeLifecycle.values) {
    if (lifecycle.name == raw) return lifecycle;
  }
  throw const FormatException('Unknown notice lifecycle');
}

/// Structured class arrangements are valid only for their explicit notice type.
void validateArrangement(AnnouncementType? type, ClassArrangement? arrangement) {
  if (arrangement == null) return;
  if (type == AnnouncementType.classSuspension &&
      arrangement != ClassArrangement.faceToFace) return;
  if (type == AnnouncementType.resumption &&
      arrangement != ClassArrangement.fullSuspension) return;
  if (type == AnnouncementType.partialSuspension && arrangement == null) return;
  throw const FormatException('Arrangement is not valid for announcement type');
}


CampusCoverage? _parseCampusCoverage(Object? value) {
  if (value == null) return null;
  if (value is! String) throw const FormatException('Invalid campusCoverage');
  for (final scope in CampusCoverage.values) {
    if (scope.name == value) return scope;
  }
  throw const FormatException('Unsupported campusCoverage');
}

NoticeCategory? _parseNoticeCategory(Object? value) {
  if (value == null) return null;
  if (value is! String) throw const FormatException('Invalid notice category');
  for (final category in NoticeCategory.values) {
    if (category.name == value) return category;
  }
  throw const FormatException('Unsupported notice category');
}

/// A date-only field is NOT a timestamp. Its precision survives the cache.
/// A strict ISO calendar date never silently becomes midnight or 11:59 PM.
DateTime? _dateOnly(String? value, String field) {
  if (value == null) return null;
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    throw FormatException('Invalid $field: expected YYYY-MM-DD');
  }
  final year = int.parse(value.substring(0, 4));
  final month = int.parse(value.substring(5, 7));
  final day = int.parse(value.substring(8, 10));
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    throw FormatException('Invalid calendar date in $field');
  }
  return date;
}

void _validateNoticePeriod({
  required DateTime? start,
  required DateTime? end,
  required String? startDate,
  required String? endDate,
}) {
  if (start != null && end != null && end.isBefore(start)) {
    throw const FormatException('Notice effective end precedes start');
  }
  final a = _dateOnly(startDate, 'effectiveStartDate');
  final b = _dateOnly(endDate, 'effectiveEndDate');
  if (a != null && b != null && b.isBefore(a)) {
    throw const FormatException('Notice effective end date precedes start date');
  }
  if ((start != null || end != null) && (a != null || b != null)) {
    throw const FormatException('Conflicting date-only and exact-time notice fields');
  }
}

class HomeNotice {
  const HomeNotice({required this.id, required this.title, required this.issuer,
    required this.publishedAt, required this.message,
    this.updatedAt, this.effectiveStart, this.effectiveEnd,
    this.effectiveStartDate, this.effectiveEndDate,
    this.affectedScope, this.issuerDescriptor, this.classMode,
    this.category, this.campusCoverage,
    this.announcementType, this.arrangement, this.lifecycle,
    this.issuerOrganizationId, this.issuerType, this.jurisdictionId,
    this.schoolSectors = const [], this.sourceVersion,
    this.sourceUrl,
    this.schoolIds = const [], this.campusIds = const [], this.levelIds = const [],
    this.cities = const [], this.retracted = false, this.emergency = false,
    this.cached = false});

  final String id, title, issuer, message;
  final DateTime publishedAt;
  final DateTime? updatedAt, effectiveStart, effectiveEnd;
  final String? effectiveStartDate, effectiveEndDate;
  final String? affectedScope, issuerDescriptor, classMode;
  final NoticeCategory? category;
  final CampusCoverage? campusCoverage;
  final AnnouncementType? announcementType;
  final ClassArrangement? arrangement;
  final NoticeLifecycle? lifecycle;
  final String? issuerOrganizationId, issuerType, jurisdictionId, sourceVersion, sourceUrl;
  final List<SchoolSector> schoolSectors;

  String? get typeLabel {
    if (announcementType != null) return announcementType!.label;
    return switch (category) {
      NoticeCategory.classSuspension => 'Class suspension',
      NoticeCategory.advisory => 'Advisory',
      NoticeCategory.emergency => 'Emergency',
      NoticeCategory.campusClosure => 'Campus closure',
      NoticeCategory.scheduleChange => 'Schedule change',
      null => null,
    };
  }

  bool get isClassUpdate => announcementType == AnnouncementType.classSuspension ||
    announcementType == AnnouncementType.partialSuspension ||
    announcementType == AnnouncementType.resumption ||
    (announcementType == null && category == NoticeCategory.classSuspension);
  bool get isEmergency => announcementType == AnnouncementType.emergency ||
    (announcementType == null && (emergency || category == NoticeCategory.emergency));

  /// Never display drafts, unpublished or cancelled data as current notices.
  bool get isPublishedVisible => !retracted &&
    (announcementType != null
      ? lifecycle == NoticeLifecycle.published
      : lifecycle == null || lifecycle == NoticeLifecycle.published);

  /// Informational notices are independent of HomeStatus and cannot govern it.
  bool get isClassStatusEvidence => announcementType == AnnouncementType.classSuspension ||
    announcementType == AnnouncementType.partialSuspension ||
    announcementType == AnnouncementType.resumption;

  final List<String> schoolIds, campusIds, levelIds, cities;
  final bool retracted, emergency, cached;

  CampusCoverage get resolvedCampusCoverage => campusCoverage ??
    (campusIds.isNotEmpty ? CampusCoverage.targeted : CampusCoverage.unspecified);

  /// Unknown is NOT "All campuses". Targeted scope must explicitly include
  /// this campus; a universal flag is accepted only when supplied by the
  /// verified announcements contract, never inferred by the client.
  /// The future backend must still supply a trusted, scope-resolved audience.
  /// Only local fixture metadata can be used for this client-side preview match.
  bool appliesTo(StudentProfile profile) {
    if (!isPublishedVisible) return false;
    if (announcementType != null) {
      if (issuerOrganizationId == null || issuerOrganizationId!.trim().isEmpty) {
        return false;
      }
      if (levelIds.isEmpty || !levelIds.contains(profile.educationLevel)) return false;
      if (issuerType == 'lgu') {
        if (jurisdictionId == null || profile.jurisdictionId == null ||
            jurisdictionId != profile.jurisdictionId ||
            profile.schoolSector == null || schoolSectors.isEmpty ||
            !schoolSectors.contains(profile.schoolSector)) return false;
        if (campusIds.isNotEmpty && !campusIds.contains(profile.campusId)) return false;
      } else if (issuerType == 'school') {
        if (schoolIds.isEmpty || !schoolIds.contains(profile.schoolId)) return false;
        if (resolvedCampusCoverage != CampusCoverage.all &&
            !(resolvedCampusCoverage == CampusCoverage.targeted &&
              campusIds.contains(profile.campusId))) return false;
      } else {
        // No authoritative issuer class: cannot infer a broad audience.
        return false;
      }
      return true;
    }
    // Old scope lists may omit these fields; omission is unknown, not a
    // universal grant. Keep the cached record, but never claim it applies.
    if (schoolIds.isEmpty || levelIds.isEmpty) return false;
    return schoolIds.contains(profile.schoolId) &&
      (resolvedCampusCoverage == CampusCoverage.all ||
       (resolvedCampusCoverage == CampusCoverage.targeted &&
        campusIds.contains(profile.campusId))) &&
      levelIds.contains(profile.educationLevel) &&
      (cities.isEmpty || cities.contains(profile.city));
  }

  HomeNotice asCached() => HomeNotice(id: id, title: title, issuer: issuer,
    publishedAt: publishedAt, message: message, updatedAt: updatedAt,
    effectiveStart: effectiveStart, effectiveEnd: effectiveEnd,
    effectiveStartDate: effectiveStartDate, effectiveEndDate: effectiveEndDate,
    affectedScope: affectedScope, issuerDescriptor: issuerDescriptor,
    classMode: classMode, category: category, campusCoverage: campusCoverage,
    announcementType: announcementType, arrangement: arrangement,
    lifecycle: lifecycle, issuerOrganizationId: issuerOrganizationId,
    issuerType: issuerType, jurisdictionId: jurisdictionId,
    schoolSectors: schoolSectors, sourceVersion: sourceVersion, sourceUrl: sourceUrl,
    schoolIds: schoolIds, campusIds: campusIds, levelIds: levelIds,
    cities: cities, retracted: retracted, emergency: emergency, cached: true);

  factory HomeNotice.fromJson(Map<String, dynamic> json) {
    if (json['official'] != true) throw const FormatException('Unofficial notice');
    final noticeType = AnnouncementType.parse(json['announcementType']);
    final arrangement = ClassArrangement.parse(json['arrangement']);
    validateArrangement(noticeType, arrangement);
    final lifecycle = parseNoticeLifecycle(json['lifecycle']);
    final sectors = stringList(json['schoolSectors'])
      .map((value) => parseSchoolSector(value)!).toList(growable: false);
    final geo = optionalString(json, 'jurisdictionId');
    if (geo != null && !RegExp(r'^\d{10}$').hasMatch(geo)) {
      throw const FormatException('Invalid notice jurisdiction');
    }
    final campusIds = stringList(json['campusIds']);
    final coverage = _parseCampusCoverage(json['campusCoverage']);
    if ((coverage == CampusCoverage.all && campusIds.isNotEmpty) ||
        (coverage == CampusCoverage.targeted && campusIds.isEmpty) ||
        (coverage == CampusCoverage.unspecified && campusIds.isNotEmpty)) {
      throw const FormatException('Inconsistent campus authority');
    }
    final start = json['effectiveStart'] == null ? null
      : parseAuthoritativeTime(json['effectiveStart'], 'effectiveStart');
    final end = json['effectiveEnd'] == null ? null
      : parseAuthoritativeTime(json['effectiveEnd'], 'effectiveEnd');
    final startDate = optionalString(json, 'effectiveStartDate');
    final endDate = optionalString(json, 'effectiveEndDate');
    _validateNoticePeriod(start: start, end: end,
      startDate: startDate, endDate: endDate);
    return HomeNotice(
      id: requiredString(json, 'id'), title: requiredString(json, 'title'),
      issuer: requiredString(json, 'issuer'),
      publishedAt: parseAuthoritativeTime(json['publishedAt'], 'publishedAt'),
      message: requiredString(json, 'message'),
      updatedAt: json['updatedAt'] == null ? null
        : parseAuthoritativeTime(json['updatedAt'], 'updatedAt'),
      effectiveStart: start, effectiveEnd: end,
      effectiveStartDate: startDate, effectiveEndDate: endDate,
      affectedScope: optionalString(json, 'affectedScope'),
      issuerDescriptor: optionalString(json, 'issuerDescriptor'),
      classMode: optionalString(json, 'classMode'),
      category: _parseNoticeCategory(json['category']),
      announcementType: noticeType, arrangement: arrangement,
      lifecycle: lifecycle, issuerOrganizationId: optionalString(json, 'issuerOrganizationId'),
      issuerType: optionalString(json, 'issuerType'), jurisdictionId: geo,
      schoolSectors: sectors, sourceVersion: optionalString(json, 'sourceVersion'),
      sourceUrl: optionalString(json, 'sourceUrl'),
      campusCoverage: coverage,
      schoolIds: stringList(json['schoolIds']), campusIds: campusIds,
      levelIds: stringList(json['levelIds']), cities: stringList(json['cities']),
      retracted: json['retracted'] == true, emergency: json['emergency'] == true,
    );
  }

  Map<String, dynamic> toCacheJson() => {
    'id': id, 'title': title, 'issuer': issuer, 'message': message,
    'publishedAt': publishedAt.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
    'effectiveStart': effectiveStart?.toIso8601String(),
    'effectiveEnd': effectiveEnd?.toIso8601String(),
    'effectiveStartDate': effectiveStartDate,
    'effectiveEndDate': effectiveEndDate,
    'affectedScope': affectedScope, 'issuerDescriptor': issuerDescriptor,
    'classMode': classMode, 'category': category?.name,
    'announcementType': announcementType?.id,
    'arrangement': arrangement?.id,
    'lifecycle': lifecycle?.name,
    'issuerOrganizationId': issuerOrganizationId,
    'issuerType': issuerType, 'jurisdictionId': jurisdictionId,
    'schoolSectors': schoolSectors.map((sector) => sector.name).toList(),
    'sourceVersion': sourceVersion, 'sourceUrl': sourceUrl,
    'campusCoverage': campusCoverage?.name,
    'schoolIds': schoolIds, 'campusIds': campusIds,
    'levelIds': levelIds, 'cities': cities,
    'retracted': retracted, 'emergency': emergency,
  };

  factory HomeNotice.fromCacheJson(Map<String, dynamic> j) {
    final start = j['effectiveStart'] == null ? null
      : DateTime.parse(j['effectiveStart'] as String);
    final end = j['effectiveEnd'] == null ? null
      : DateTime.parse(j['effectiveEnd'] as String);
    final startDate = optionalString(j, 'effectiveStartDate');
    final endDate = optionalString(j, 'effectiveEndDate');
    _validateNoticePeriod(start: start, end: end,
      startDate: startDate, endDate: endDate);
    final type = AnnouncementType.parse(j['announcementType']);
    final arrangement = ClassArrangement.parse(j['arrangement']);
    validateArrangement(type, arrangement);
    final geo = optionalString(j, 'jurisdictionId');
    if (geo != null && !RegExp(r'^\d{10}$').hasMatch(geo)) {
      throw const FormatException('Invalid cached jurisdiction');
    }
    final campusIds = stringList(j['campusIds']);
    final coverage = _parseCampusCoverage(j['campusCoverage']);
    if ((coverage == CampusCoverage.all && campusIds.isNotEmpty) ||
        (coverage == CampusCoverage.targeted && campusIds.isEmpty) ||
        (coverage == CampusCoverage.unspecified && campusIds.isNotEmpty)) {
      throw const FormatException('Inconsistent cached campus coverage');
    }
    return HomeNotice(
      id: j['id'] as String, title: j['title'] as String,
      issuer: j['issuer'] as String, message: j['message'] as String,
      publishedAt: DateTime.parse(j['publishedAt'] as String),
      updatedAt: j['updatedAt'] == null ? null
        : DateTime.parse(j['updatedAt'] as String),
      effectiveStart: start, effectiveEnd: end,
      effectiveStartDate: startDate, effectiveEndDate: endDate,
      affectedScope: j['affectedScope'] as String?,
      issuerDescriptor: j['issuerDescriptor'] as String?,
      classMode: j['classMode'] as String?,
      category: _parseNoticeCategory(j['category']),
      announcementType: type, arrangement: arrangement,
      lifecycle: parseNoticeLifecycle(j['lifecycle']),
      issuerOrganizationId: optionalString(j, 'issuerOrganizationId'),
      issuerType: optionalString(j, 'issuerType'), jurisdictionId: geo,
      schoolSectors: stringList(j['schoolSectors'])
        .map((value) => parseSchoolSector(value)!).toList(growable: false),
      sourceVersion: optionalString(j, 'sourceVersion'),
      sourceUrl: optionalString(j, 'sourceUrl'),
      campusCoverage: coverage,
      schoolIds: stringList(j['schoolIds']), campusIds: campusIds,
      levelIds: stringList(j['levelIds']), cities: stringList(j['cities']),
      retracted: j['retracted'] == true, emergency: j['emergency'] == true,
      cached: true,
    );
  }
}

/// Current notice eligibility is distinct from recency and class status.
/// Time-aware instants use a half-open interval [start, end). Date-only
/// scopes use inclusive Philippines calendar dates without inventing times.
/// A missing end/validity is UNKNOWN, never an eternal active notice.
DateTime manilaCalendarDate(DateTime instant) {
  final value = instant.toUtc().add(const Duration(hours: 8));
  return DateTime.utc(value.year, value.month, value.day);
}

bool noticeCurrentlyEffective(HomeNotice notice, DateTime now) {
  if (!notice.isPublishedVisible || notice.publishedAt.isAfter(now)) return false;
  if (notice.effectiveStart != null && notice.effectiveEnd != null) {
    return !now.isBefore(notice.effectiveStart!) &&
      now.isBefore(notice.effectiveEnd!);
  }
  if (notice.effectiveStartDate != null) {
    final today = manilaCalendarDate(now);
    final start = _dateOnly(notice.effectiveStartDate, 'effectiveStartDate')!;
    // Explicit one-day date-only validity ends at the next Manila day.
    final end = _dateOnly(notice.effectiveEndDate ?? notice.effectiveStartDate,
      'effectiveEndDate')!;
    return !today.isBefore(start) && !today.isAfter(end);
  }
  return false;
}

/// An already-published announcement can be future-effective without being
/// falsely described as an active suspension.
bool noticeStartsLater(HomeNotice notice, DateTime now) {
  if (!notice.isPublishedVisible || notice.publishedAt.isAfter(now)) return false;
  if (notice.effectiveStart != null) return now.isBefore(notice.effectiveStart!);
  if (notice.effectiveStartDate != null) {
    return manilaCalendarDate(now).isBefore(
      _dateOnly(notice.effectiveStartDate, 'effectiveStartDate')!);
  }
  return false;
}

class HomeWeather {
  const HomeWeather({required this.condition, required this.description,
    required this.celsius, required this.city, required this.provider,
    required this.updatedAt, this.cached = false});
  final WeatherCondition condition;
  final String description, city, provider;
  final double celsius;
  final DateTime updatedAt;
  final bool cached;

  HomeWeather asCached() => HomeWeather(condition: condition, description: description,
    celsius: celsius, city: city, provider: provider,
    updatedAt: updatedAt, cached: true);

  factory HomeWeather.fromJson(Map<String, dynamic> j) {
    final temp = j['celsius'];
    if (temp is! num || !temp.isFinite || temp < -100 || temp > 65) {
      throw const FormatException('Invalid temperature');
    }
    return HomeWeather(condition: WeatherCondition.values.firstWhere(
      (e) => e.name == j['condition'], orElse: () => WeatherCondition.unknown),
      description: requiredString(j, 'description'), celsius: temp.toDouble(),
      city: requiredString(j, 'city'), provider: requiredString(j, 'provider'),
      updatedAt: parseAuthoritativeTime(j['updatedAt'], 'weather.updatedAt'));
  }

  Map<String, dynamic> toCacheJson() => {'condition': condition.name,
    'description': description, 'celsius': celsius, 'city': city,
    'provider': provider, 'updatedAt': updatedAt.toIso8601String()};

  factory HomeWeather.fromCacheJson(Map<String, dynamic> j) => HomeWeather(
    condition: WeatherCondition.values.firstWhere((e) => e.name == j['condition']),
    description: j['description'] as String, celsius: (j['celsius'] as num).toDouble(),
    city: j['city'] as String, provider: j['provider'] as String,
    updatedAt: DateTime.parse(j['updatedAt'] as String), cached: true);
}

/// The dedicated resolved class status may link only to an associated class
/// update; never an unrelated advisory/emergency with the same ID.
bool noticeSupportsClassStatusLink(HomeNotice notice) =>
  notice.isPublishedVisible && notice.isClassUpdate;

List<HomeNotice> relevantRecentNotices(List<HomeNotice> notices,
    StudentProfile profile, {int max = 2}) {
  final sorted = notices.where((notice) => notice.appliesTo(profile) && !notice.isEmergency).toList()
    ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  return sorted.take(max).toList(growable: false);
}

HomeNotice? activeEmergency(List<HomeNotice> notices, StudentProfile profile, DateTime now) {
  final active = notices.where((n) => n.isEmergency && n.appliesTo(profile) &&
    noticeCurrentlyEffective(n, now)).toList()
    ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  return active.isEmpty ? null : active.first;
}
