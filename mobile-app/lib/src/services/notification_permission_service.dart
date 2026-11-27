import 'package:permission_handler/permission_handler.dart';
import '../domain/setup_selection.dart';

class NotificationPermissionService {
  Future<NotificationPermissionState> request() async {
    try {
      final current = await Permission.notification.status;
      if (current.isGranted) return NotificationPermissionState.granted;
      if (current.isPermanentlyDenied || current.isRestricted) {
        return NotificationPermissionState.denied;
      }
      final result = await Permission.notification.request();
      return result.isGranted
          ? NotificationPermissionState.granted
          : NotificationPermissionState.denied;
    } catch (_) {
      return NotificationPermissionState.unavailable;
    }
  }
}
