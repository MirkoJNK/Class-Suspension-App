import 'school.dart';
import 'setup_selection.dart';

/// A followed school/campus/level, independent of the currently viewed campus.
class FollowedCampus {
  const FollowedCampus({required this.schoolId, required this.schoolName,
    required this.campusId, required this.campusName, required this.city,
    required this.educationLevel, this.latitude, this.longitude,
    this.jurisdictionId, this.schoolSector});

  final String schoolId, schoolName, campusId, campusName, city, educationLevel;
  final double? latitude, longitude;
  final String? jurisdictionId;
  final SchoolSector? schoolSector;

  /// Composite identity is intentionally deterministic across installations.
  String get id => '$schoolId\u001f$campusId\u001f$educationLevel';

  static FollowedCampus fromProfile(StudentProfile p) => FollowedCampus(
    schoolId: p.schoolId, schoolName: p.schoolName, campusId: p.campusId,
    campusName: p.campusName, city: p.city, educationLevel: p.educationLevel,
    latitude: p.latitude, longitude: p.longitude,
    jurisdictionId: p.jurisdictionId, schoolSector: p.schoolSector,
  );

  factory FollowedCampus.fromDirectory(School school, Campus campus,
      EducationLevel level) {
    if (!campus.active || !school.campuses.any((c) => c.id == campus.id && c.active) ||
        !campus.levels.contains(level)) {
      throw StateError('School, campus and level do not match');
    }
    return FollowedCampus(schoolId: school.id, schoolName: school.name,
      campusId: campus.id, campusName: campus.name, city: campus.city,
      educationLevel: level.id, latitude: campus.latitude,
      longitude: campus.longitude, jurisdictionId: campus.jurisdictionId,
      schoolSector: school.sector);
  }

  StudentProfile asProfile(StudentProfile template) => StudentProfile(
    schoolId: schoolId, schoolName: schoolName, campusId: campusId,
    campusName: campusName, city: city, latitude: latitude, longitude: longitude,
    educationLevel: educationLevel,
    jurisdictionId: jurisdictionId, schoolSector: schoolSector,
    notificationsRequested: template.notificationsRequested,
    notificationPermission: template.notificationPermission,
  );

  Map<String, dynamic> toJson() => {
    'schoolId': schoolId, 'schoolName': schoolName,
    'campusId': campusId, 'campusName': campusName, 'city': city,
    'educationLevel': educationLevel,
    if (jurisdictionId != null) 'jurisdictionId': jurisdictionId,
    if (schoolSector != null) 'schoolSector': schoolSector!.name,
    if (latitude != null && longitude != null) ...{
      'latitude': latitude, 'longitude': longitude,
    },
  };

  factory FollowedCampus.fromJson(Map<String, dynamic> map) {
    // Use existing strict profile validation, including level and coordinates.
    final parsed = StudentProfile.fromJson({
      ...map, 'notificationsRequested': false,
      'notificationPermission': NotificationPermissionState.notRequested.name,
    });
    return FollowedCampus.fromProfile(parsed);
  }
}

/// Saved local intent; actual OS permission and push delivery are separate.
class SettingsPreferences {
  const SettingsPreferences({this.reminderEnabled = false,
    this.reminderMinutes = 330, this.skipWeekends = true,
    this.suspensionNotifications = false, this.weatherNotifications = false});
  final bool reminderEnabled, skipWeekends, suspensionNotifications,
    weatherNotifications;
  final int reminderMinutes; // Local wall-clock minutes after midnight.

  SettingsPreferences copyWith({bool? reminderEnabled, int? reminderMinutes,
    bool? skipWeekends, bool? suspensionNotifications,
    bool? weatherNotifications}) => SettingsPreferences(
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderMinutes: reminderMinutes ?? this.reminderMinutes,
      skipWeekends: skipWeekends ?? this.skipWeekends,
      suspensionNotifications: suspensionNotifications ?? this.suspensionNotifications,
      weatherNotifications: weatherNotifications ?? this.weatherNotifications,
    );

  Map<String, dynamic> toJson() => {
    'reminderEnabled': reminderEnabled, 'reminderMinutes': reminderMinutes,
    'skipWeekends': skipWeekends,
    'suspensionNotifications': suspensionNotifications,
    'weatherNotifications': weatherNotifications,
  };

  factory SettingsPreferences.fromJson(Map<String, dynamic> map) {
    final minutes = map['reminderMinutes'];
    if (minutes is! int || minutes < 0 || minutes >= 1440) {
      throw const FormatException('Invalid reminder time');
    }
    for (final key in ['reminderEnabled', 'skipWeekends',
      'suspensionNotifications', 'weatherNotifications']) {
      if (map[key] is! bool) throw FormatException('Invalid $key');
    }
    return SettingsPreferences(
      reminderEnabled: map['reminderEnabled'] as bool,
      reminderMinutes: minutes,
      skipWeekends: map['skipWeekends'] as bool,
      suspensionNotifications: map['suspensionNotifications'] as bool,
      weatherNotifications: map['weatherNotifications'] as bool,
    );
  }

  String get readableTime {
    final hour24 = reminderMinutes ~/ 60;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = (reminderMinutes % 60).toString().padLeft(2, '0');
    return '$hour12:$minute ${hour24 < 12 ? 'AM' : 'PM'}';
  }
}

class SettingsSnapshot {
  SettingsSnapshot({required List<FollowedCampus> follows,
    required this.activeId, required this.preferences})
      : follows = List.unmodifiable(follows) {
    final ids = this.follows.map((f) => f.id).toList();
    if (ids.toSet().length != ids.length) {
      throw const FormatException('Duplicate followed campus and level');
    }
    if (this.follows.isEmpty && activeId != null ||
        this.follows.isNotEmpty && !ids.contains(activeId)) {
      throw const FormatException('Invalid currently viewed school');
    }
  }

  final List<FollowedCampus> follows;
  final String? activeId;
  final SettingsPreferences preferences;
  FollowedCampus? get activeFollow {
    for (final f in follows) { if (f.id == activeId) return f; }
    return null;
  }

  SettingsSnapshot withAdded(FollowedCampus value) {
    if (follows.any((f) => f.id == value.id)) {
      throw StateError('You are already following this campus and level');
    }
    return SettingsSnapshot(follows: [...follows, value],
      activeId: activeId ?? value.id, preferences: preferences);
  }

  SettingsSnapshot withEdited(String oldId, FollowedCampus value) {
    if (!follows.any((f) => f.id == oldId)) throw StateError('School not found');
    if (follows.any((f) => f.id == value.id && f.id != oldId)) {
      throw StateError('You are already following this campus and level');
    }
    return SettingsSnapshot(
      follows: [for (final f in follows) f.id == oldId ? value : f],
      activeId: activeId == oldId ? value.id : activeId,
      preferences: preferences);
  }

  SettingsSnapshot withRemoved(String id) {
    final remaining = follows.where((f) => f.id != id).toList();
    if (remaining.length == follows.length) throw StateError('School not found');
    return SettingsSnapshot(follows: remaining,
      activeId: activeId == id ? (remaining.isEmpty ? null : remaining.first.id) : activeId,
      preferences: preferences);
  }

  SettingsSnapshot viewing(String id) {
    if (!follows.any((f) => f.id == id)) throw StateError('School not found');
    return SettingsSnapshot(follows: follows, activeId: id, preferences: preferences);
  }

  SettingsSnapshot withPreferences(SettingsPreferences next) => SettingsSnapshot(
    follows: follows, activeId: activeId, preferences: next);

  Map<String, dynamic> toJson() => {
    'version': 1, 'activeId': activeId,
    'follows': follows.map((f) => f.toJson()).toList(),
    'preferences': preferences.toJson(),
  };

  factory SettingsSnapshot.fromJson(Map<String, dynamic> map) {
    if (map['version'] != 1 || map['follows'] is! List ||
        map['preferences'] is! Map) {
      throw const FormatException('Unsupported saved settings');
    }
    final original = (map['follows'] as List).map((entry) =>
      Map<String, dynamic>.from(entry as Map)).toList();
    final migrated = original.map(FollowedCampus.fromJson).toList();
    final rawActive = map['activeId'] as String?;
    var active = rawActive;
    final unique = <String, FollowedCampus>{};
    for (var i = 0; i < migrated.length; i++) {
      final row = original[i];
      final previousId = '${row['schoolId']}\u001f${row['campusId']}\u001f${row['educationLevel']}';
      if (rawActive == previousId) active = migrated[i].id;
      unique.putIfAbsent(migrated[i].id, () => migrated[i]);
    }
    return SettingsSnapshot(
      follows: unique.values.toList(), activeId: active,
      preferences: SettingsPreferences.fromJson(
        Map<String, dynamic>.from(map['preferences'] as Map)),
    );
  }
}
