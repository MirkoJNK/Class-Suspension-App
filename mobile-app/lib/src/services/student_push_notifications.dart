import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config/preview_mode.dart';
import '../domain/settings_models.dart';

class StudentPushNotifications {
  StudentPushNotifications._(this._endpoint, this._vapidKey, this._platform);

  static const _androidNotifications = MethodChannel('ready_to_go/push');
  final Uri _endpoint;
  final String? _vapidKey;
  final String _platform;
  final _auth = FirebaseAuth.instance;
  final _messaging = FirebaseMessaging.instance;
  Future<void> _pending = Future<void>.value();
  String? _registeredToken;
  SettingsSnapshot? _settings;
  StreamSubscription<RemoteMessage>? _messages;
  StreamSubscription<String>? _tokenRefresh;

  static StudentPushNotifications? initialize() {
    const key = String.fromEnvironment('READY_TO_GO_WEB_PUSH_KEY');
    const authEmulator = String.fromEnvironment('READY_TO_GO_AUTH_EMULATOR_HOST');
    final base = Uri.tryParse(configuredDirectoryApiBaseUrl);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if ((!android && (!kIsWeb || key.isEmpty)) || authEmulator.isNotEmpty ||
        base == null || !isAllowedApiBase(base)) {
      return null;
    }
    try {
      final prefix = base.path.replaceFirst(RegExp(r'/$'), '');
      final endpoint = base.replace(path: '$prefix/v1/student/push-registration', query: '');
      final push = StudentPushNotifications._(endpoint, kIsWeb ? key : null, android ? 'android' : 'web');
      if (android) {
        push._tokenRefresh = push._messaging.onTokenRefresh.listen((_) {
          if (push._settings != null) push.update(push._settings);
        }, onError: (Object _) {});
      }
      if (android || kDebugMode) {
        push._messages = FirebaseMessaging.onMessage.listen((message) {
          if (kDebugMode) debugPrint('Ready to Go received FCM message ${message.messageId}.');
          if (android && push._auth.currentUser != null && push._registeredToken != null) {
            unawaited(push._showAndroidNotification(message));
          }
        });
      }
      return push;
    } on FirebaseException {
      return null;
    }
  }

  Future<void> _showAndroidNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    try {
      await _androidNotifications.invokeMethod<void>('showNotification', {
        'id': message.messageId ?? DateTime.now().microsecondsSinceEpoch.toString(),
        'title': notification.title,
        'body': notification.body,
        'emergency': message.data['category'] == 'emergencies',
      });
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Android push display failed (${error.code}).');
    }
  }

  void update(SettingsSnapshot? settings) {
    _settings = settings;
    _pending = _pending.then((_) => _sync()).catchError((Object error) {
      if (kDebugMode) {
        final reason = error is FirebaseException ? '${error.plugin}/${error.code}' :
            error is StateError ? error.message : error.runtimeType;
        debugPrint('Student push registration failed ($reason).');
      }
    });
  }

  Future<void> unregister() async {
    await _pending;
    _settings = null;
    final user = _auth.currentUser;
    if (user == null) return;
    final token = _registeredToken ?? await _existingToken();
    if (token == null) return;
    try {
      await _request(user, token);
    } finally {
      await _messaging.deleteToken();
      _registeredToken = null;
    }
  }

  Future<String?> _existingToken() async {
    if (kIsWeb && !await _messaging.isSupported()) {
      throw StateError('This browser does not support FCM web push.');
    }
    final permission = await _messaging.getNotificationSettings();
    if (permission.authorizationStatus != AuthorizationStatus.authorized) {
      if (kDebugMode) debugPrint('Push permission is ${permission.authorizationStatus.name}.');
      return null;
    }
    return _messaging.getToken(vapidKey: _vapidKey);
  }

  Future<void> _sync() async {
    final user = _auth.currentUser;
    final settings = _settings;
    if (user == null) return;
    if (settings == null || settings.follows.isEmpty) {
      final previous = _registeredToken;
      if (previous != null) await _request(user, previous);
      _registeredToken = null;
      return;
    }
    final token = await _existingToken();
    final previous = _registeredToken;
    if (previous != null && previous != token) {
      await _request(user, previous);
      _registeredToken = null;
    }
    if (token == null || user.uid != _auth.currentUser?.uid) return;
    await _request(user, token, settings: settings);
    _registeredToken = token;
  }

  Future<void> _request(User user, String token, {SettingsSnapshot? settings}) async {
    final idToken = await user.getIdToken();
    if (idToken == null) throw StateError('Firebase ID token unavailable.');
    final headers = {'Authorization': 'Bearer $idToken', 'Content-Type': 'application/json'};
    final data = <String, Object>{'token': token};
    if (settings != null) {
      final prefs = settings.preferences;
      data.addAll({
        'platform': _platform,
        'follows': [for (final follow in settings.follows) {
          'schoolId': follow.schoolId,
          'campusId': follow.campusId,
          'levelId': follow.educationLevel,
        }],
        'categories': {
          'suspensions': prefs.suspensionNotifications,
          'emergencies': true,
          'weather': prefs.weatherNotifications,
          'reminders': prefs.reminderEnabled,
        },
      });
    }
    final body = jsonEncode(data);
    final response = await (settings == null
      ? http.delete(_endpoint, headers: headers, body: body)
      : http.put(_endpoint, headers: headers, body: body))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError('Registration API returned HTTP ${response.statusCode}.');
    }
  }

  void dispose() {
    unawaited(_tokenRefresh?.cancel());
    unawaited(_messages?.cancel());
  }
}
