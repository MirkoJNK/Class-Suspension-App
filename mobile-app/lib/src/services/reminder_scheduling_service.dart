import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../data/settings_store.dart';

/// A future scheduler must use the same trusted campus-status resolver as Home
/// and deduplicate the user's logical reminder for each Philippine local day.
/// This interface intentionally does not fabricate local or push delivery.
abstract class ReminderSchedulingService {
  Future<bool> get deliveryAvailable;
  Future<bool> reconcilePreferences();
}

class UnavailableReminderSchedulingService implements ReminderSchedulingService {
  const UnavailableReminderSchedulingService();
  @override
  Future<bool> get deliveryAvailable async => false;
  @override
  Future<bool> reconcilePreferences() async => false;
}

/// Local morning reminder. It never claims a class status; it only prompts
/// the student to open the app, where the trusted status is shown.
class LocalReminderSchedulingService implements ReminderSchedulingService {
  LocalReminderSchedulingService({SettingsStore? store, FlutterLocalNotificationsPlugin? plugin})
      : _store = store ?? SettingsStore(),
        _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final SettingsStore _store;
  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  // Fixed IDs (7101 = Mon ... 7107 = Sun) so rescheduling replaces, never duplicates.
  static const _baseId = 7100;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Manila'));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  @override
  Future<bool> get deliveryAvailable async {
    try {
      return (await Permission.notification.status).isGranted;
    } catch (_) {
      return false;
    }
  }

  tz.TZDateTime _nextOccurrence(int weekday, int minutes) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    while (t.weekday != weekday || !t.isAfter(now)) {
      t = t.add(const Duration(days: 1));
    }
    return t;
  }

  Future<void> _cancelAll() async {
    for (var d = 1; d <= 7; d++) {
      await _plugin.cancel(id: _baseId + d);
    }
  }

  /// Rebuilds the schedule from saved settings. Returns true only when
  /// reminders are actually scheduled.
  @override
  Future<bool> reconcilePreferences() async {
    try {
      await _init();
      final prefs = (await _store.load())?.preferences;
      await _cancelAll();
      if (prefs == null || !prefs.reminderEnabled || !await deliveryAvailable) {
        return false;
      }
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'morning_reminder',
          'Morning reminder',
          channelDescription: 'Daily reminder to check your class status',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );
      final days = prefs.skipWeekends ? [1, 2, 3, 4, 5] : [1, 2, 3, 4, 5, 6, 7];
      for (final d in days) {
        await _plugin.zonedSchedule(
          id: _baseId + d,
          title: 'Good morning!',
          body: 'Check today\'s class status before you head out.',
          scheduledDate: _nextOccurrence(d, prefs.reminderMinutes),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
      return true;
    } catch (_) {
      return false; // e.g. unsupported platform or scheduling failure
    }
  }
}