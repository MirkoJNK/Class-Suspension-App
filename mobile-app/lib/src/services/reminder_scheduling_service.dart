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
