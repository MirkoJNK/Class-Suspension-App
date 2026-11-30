import '../../services/reminder_scheduling_service.dart';
import 'package:flutter/material.dart';
import '../../data/school_directory.dart';
import '../../data/preview_school_catalog.dart';
import '../../config/preview_mode.dart';
import '../../services/auth_repository.dart';
import '../auth/auth_entry_screen.dart';
import '../../data/settings_store.dart';
import '../../domain/setup_selection.dart';
import '../../domain/settings_models.dart';
import '../../services/notification_permission_service.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/soft_cloud.dart';
import '../../widgets/living_illustrations.dart' show readyReduceMotion;
import '../home/home_ui_parts.dart' show ReadyTapSurface;
import 'settings_controls.dart';
import 'follow_school_screen.dart';
import 'manage_school_screen.dart';

/// Settings is a PageView child, not a second navigation shell.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.profile, required this.active,
    required this.onActiveProfile, required this.onNoFollows,
    this.store, this.directory, this.permissions, this.onRestartPreview,
    this.onShowPreviewScenarios, this.onShowWeatherScenarios, this.onResetPreview,
    this.previewViewingId, this.onPreviewView,
    this.authRepository, this.accountIdentity, this.onAuthenticated, this.onSignOut});
  final StudentProfile profile;
  final StudentAuthRepository? authRepository;
  final StudentIdentity? accountIdentity;
  final ValueChanged<StudentIdentity>? onAuthenticated;
  final Future<void> Function()? onSignOut;
  final bool active;
  final Future<void> Function(StudentProfile) onActiveProfile;
  final Future<void> Function() onNoFollows;
  final Future<void> Function()? onRestartPreview;
  final VoidCallback? onShowPreviewScenarios;
  final VoidCallback? onShowWeatherScenarios;
  final VoidCallback? onResetPreview;
  final String? previewViewingId;
  final Future<void> Function(FollowedCampus)? onPreviewView;
  final SettingsStore? store;
  final SchoolDirectory? directory;
  final NotificationPermissionService? permissions;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsStore _store = widget.store ?? SettingsStore();
  late final SchoolDirectory _directory = widget.directory ?? SchoolDirectory();
  late final NotificationPermissionService _permissions =
      widget.permissions ?? NotificationPermissionService();
  late final ReminderSchedulingService _reminders =
      LocalReminderSchedulingService(store: _store);
  SettingsSnapshot? _state;
  bool _loading = true, _saving = false, _accountOpening = false;
  String? _error;
  NotificationPermissionState? _lastPermission;
  String? get _viewingId => widget.previewViewingId ?? _state?.activeId;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.schoolId != widget.profile.schoolId ||
        oldWidget.profile.campusId != widget.profile.campusId ||
        oldWidget.profile.educationLevel != widget.profile.educationLevel ||
        (!oldWidget.active && widget.active)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final loaded = await _store.loadOrMigrate(widget.profile);
      if (!mounted) return;
      setState(() { _state = loaded; _loading = false; });
      // Storage is authoritative after a recovery/restart. Legacy profile is
      // synchronized to the active follow without inventing a new follow.
      final follow = loaded.activeFollow;
      if (follow != null && follow.id != FollowedCampus.fromProfile(widget.profile).id) {
        await widget.onActiveProfile(follow.asProfile(widget.profile));
      }
    } catch (_) {
      if (mounted) setState(() { _loading = false;
        _error = 'Your saved settings could not be loaded. No changes were made.'; });
    }
  }

  /// The only write path. No local visual success until verification completes.
  Future<String?> _commit(SettingsSnapshot next, {bool updateProfile = false}) async {
    final previous = _state;
    if (_saving || previous == null) return 'Another change is being saved.';
    setState(() { _saving = true; _error = null; _state = next; });
    try {
      await _store.save(next);
      if (updateProfile && next.activeFollow != null) {
        await widget.onActiveProfile(next.activeFollow!.asProfile(widget.profile));
      }
      if (mounted) setState(() { _state = next; _saving = false; });
      if (next.follows.isEmpty) {
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        await widget.onNoFollows();
      }
      return null;
    } catch (_) {
      // A write may have partially committed before its read-back failed.
      // Restore the previous coherent snapshot, without claiming success.
      try { await _store.save(previous); } catch (_) {}
      if (mounted) setState(() { _state = previous; _saving = false;
        _error = 'Changes could not be saved. Please try again.'; });
      return 'Changes could not be saved. Please try again.';
    }
  }

  Future<String?> _add(FollowedCampus follow) async {
    final old = _state!;
    if (old.follows.any((f) => f.id == follow.id)) {
      return "You're already following this campus and level.";
    }
    return _commit(old.withAdded(follow), updateProfile: old.follows.isEmpty);
  }

  Future<String?> _edit(FollowedCampus old, FollowedCampus updated) async {
    final current = _state!;
    if (current.follows.any((f) => f.id != old.id && f.id == updated.id)) {
      return "You're already following this campus and level.";
    }
    return _commit(current.withEdited(old.id, updated),
      updateProfile: current.activeId == old.id);
  }

  Future<String?> _remove(FollowedCampus follow) =>
      _commit(_state!.withRemoved(follow.id),
        updateProfile: _state!.activeId == follow.id);

  Future<String?> _view(FollowedCampus follow) {
    if (previewSchoolsEnabled &&
        PreviewSchoolCatalog.isKnownFixtureSchool(follow.schoolId) &&
        !PreviewSchoolCatalog.isSelectable(follow.schoolId,
          follow.campusId, follow.educationLevel)) {
      return Future<String?>.value('This campus is no longer offered. Change campus or level first.');
    }
    if (widget.onPreviewView != null) {
      return widget.onPreviewView!(follow).then<String?>((_) => null,
        onError: (Object _) => 'Could not switch schools. Please try again.');
    }
    return _commit(_state!.viewing(follow.id), updateProfile: true);
  }

  Route<T> _route<T>(Widget page) => PageRouteBuilder<T>(
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionDuration: readyReduceMotion(context)
      ? Duration.zero : const Duration(milliseconds: 280),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      SlideTransition(position: Tween<Offset>(begin: const Offset(.07, 0),
        end: Offset.zero).animate(CurvedAnimation(parent: animation,
        curve: Curves.easeOutCubic)), child: child),
  );

  Future<bool> _openFollow({FollowedCampus? existing}) async {
    final result = await Navigator.of(context).push<bool>(_route(FollowSchoolScreen(
      directory: _directory, initial: existing,
      onSave: (candidate) => existing == null ? _add(candidate) : _edit(existing, candidate),
    )));
    return result == true;
  }

  Future<void> _manage(FollowedCampus follow) async {
    await Navigator.of(context).push<void>(_route(ManageSchoolScreen(
      follow: follow,
      isViewing: _viewingId == follow.id,
      onView: () => _view(follow),
      onEdit: () => _openFollow(existing: follow),
      onUnfollow: () => _remove(follow),
    )));
  }

  Future<void> _changePreference(SettingsPreferences Function(SettingsPreferences) update,
      {bool requestingPermission = false, bool notificationCategory = false}) async {
    final state = _state;
    if (state == null || _saving) return;
       final next = update(state.preferences);
    if (!state.preferences.reminderEnabled && next.reminderEnabled) {
      final permission = await _permissions.request();
      if (!mounted) return;
      setState(() => _lastPermission = permission);
    }
    final result = await _commit(state.withPreferences(next));
    if (result == null) await _reminders.reconcilePreferences();
    if (!mounted || result != null || !notificationCategory) return;
    final permission = requestingPermission ? await _permissions.request()
      : ( _lastPermission ?? widget.profile.notificationPermission );
    if (!mounted) return;
    if (requestingPermission) setState(() => _lastPermission = permission);
    // Persist permission separately from category intent; a granted OS
    // permission still cannot prove that the server will deliver push alerts.
    final template = widget.profile;
    final changed = StudentProfile(
      schoolId: template.schoolId, schoolName: template.schoolName,
      campusId: template.campusId, campusName: template.campusName,
      city: template.city, jurisdictionId: template.jurisdictionId,
      schoolSector: template.schoolSector, latitude: template.latitude,
      longitude: template.longitude, educationLevel: template.educationLevel,
      notificationsRequested: next.suspensionNotifications || next.weatherNotifications,
      notificationPermission: permission,
    );
    try {
      await widget.onActiveProfile(changed);
    } catch (_) {
      if (mounted) setState(() => _error = 'Notification permission could not be saved.');
    }
  }

  Future<void> _pickTime() async {
    final prefs = _state?.preferences;
    if (prefs == null || _saving || !prefs.reminderEnabled) return;
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: prefs.reminderMinutes ~/ 60,
        minute: prefs.reminderMinutes % 60),
      helpText: 'Morning reminder',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: child ?? const SizedBox.shrink()),
    );
    if (selected == null || !mounted) return;
    await _changePreference((p) => p.copyWith(
      reminderMinutes: selected.hour * 60 + selected.minute));
  }

  Future<void> _openAccount(AuthPage page) async {
    if (_saving || _accountOpening) return;
    setState(() => _accountOpening = true);
    try {
      final identity = await openStudentAuth(context,
        repository: widget.authRepository ?? const UnavailableStudentAuthRepository(),
        initialPage: page);
      if (identity != null && mounted) widget.onAuthenticated?.call(identity);
    } finally {
      if (mounted) setState(() => _accountOpening = false);
    }
  }

  Future<void> _logOut() async {
    if (_saving || widget.onSignOut == null) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.onSignOut!();
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to log out. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return ListView(key: const PageStorageKey('readySettingsScroll'),
      padding: const EdgeInsets.fromLTRB(23, 19, 23, 34),
      children: [Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 570),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Settings', style: readyHeading(29))),
            SoftCloud(width: 65, pauseMotion: !widget.active),
          ]),
          const SizedBox(height: 24),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(30),
            child: CircularProgressIndicator(color: ReadyColors.deepBlue))),
          if (!_loading && state == null) ...[
            Text(_error ?? 'Settings unavailable', style: readyBody(14)),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Try again')),
          ],
          if (state != null) ...[
            Text('My schools', style: readyHeading(21)),
            const SizedBox(height: 12),
            if (state.follows.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12),
              child: Text('You are not following a school yet.',
                style: readyBody(14, color: ReadyColors.secondary))),
            for (final follow in state.follows) ...[
              ReadyTapSurface(onTap: _saving ? null : () => _manage(follow),
                background: follow.id == _viewingId
                  ? ReadyColors.selected : ReadyColors.surface,
                borderColor: ReadyColors.edge, radius: 16,
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
                child: Row(children: [
                  Container(width: 41, height: 41,
                    decoration: BoxDecoration(color: ReadyColors.surface,
                      borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.school_outlined,
                      color: ReadyColors.deepBlue, size: 23)),
                  const SizedBox(width: 11),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(follow.schoolName, style: readyBody(14,
                        weight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text('${follow.campusName}, '
                        '${_levelLabel(follow.educationLevel)}',
                        style: readyBody(12.5, color: ReadyColors.secondary)),
                      if (follow.id == _viewingId) ...[
                        const SizedBox(height: 4),
                        Text('Viewing on Home', style: readyBody(11.5,
                          color: ReadyColors.deepBlue, weight: FontWeight.w800)),
                      ],
                    ])),
                  const Icon(Icons.chevron_right_rounded,
                    color: ReadyColors.deepBlue),
                ])),
              const SizedBox(height: 8),
            ],
            Material(color: Colors.transparent, child: InkWell(
              onTap: _saving ? null : () => _openFollow(),
              borderRadius: BorderRadius.circular(12),
              child: Padding(padding: const EdgeInsets.symmetric(
                horizontal: 5, vertical: 13),
                child: Row(children: [
                  const Icon(Icons.add_rounded, color: ReadyColors.deepBlue),
                  const SizedBox(width: 8),
                  Text('Follow another school', style: readyBody(14,
                    weight: FontWeight.w800, color: ReadyColors.deepBlue)),
                ])))),
            const SizedBox(height: 23),
            Text('Morning reminder', style: readyHeading(21)),
            const SizedBox(height: 12),
            SettingsGroup(children: [
              ReadySwitchRow(label: 'Morning reminder',
                subtitle: 'Check class status before leaving',
                value: state.preferences.reminderEnabled, enabled: !_saving,
                onChanged: (v) => _changePreference(
                  (p) => p.copyWith(reminderEnabled: v))),
              if (state.preferences.reminderEnabled)
                AnimatedSize(duration: readyReduceMotion(context) ? Duration.zero :
                  const Duration(milliseconds: 230), curve: Curves.easeOutCubic,
                  child: Column(children: [
                  SettingsValueRow(label: 'Remind me at',
                    value: state.preferences.readableTime,
                    onTap: _pickTime, enabled: !_saving),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Divider(color: ReadyColors.edge, height: 1)),
                  ReadySwitchRow(label: 'Skip weekends',
                    value: state.preferences.skipWeekends, enabled: !_saving,
                    onChanged: (v) => _changePreference(
                      (p) => p.copyWith(skipWeekends: v))),
                  ])),
            ]),
            const SizedBox(height: 25),
            Text('Notifications', style: readyHeading(21)),
            const SizedBox(height: 12),
            SettingsGroup(children: [
              ReadySwitchRow(label: 'Class suspensions', enabled: !_saving,
                value: state.preferences.suspensionNotifications,
                onChanged: (v) => _changePreference(
                  (p) => p.copyWith(suspensionNotifications: v),
                  requestingPermission: v, notificationCategory: true)),
              ReadySwitchRow(label: 'Weather advisories', enabled: !_saving,
                value: state.preferences.weatherNotifications,
                onChanged: (v) => _changePreference(
                  (p) => p.copyWith(weatherNotifications: v),
                  requestingPermission: v, notificationCategory: true)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                child: Row(children: [
                  Expanded(child: Text('Emergency alerts',
                    style: readyBody(14, weight: FontWeight.w800))),
                  Text('Always on', style: readyBody(12.5,
                    color: ReadyColors.deepBlue, weight: FontWeight.w800)),
                ])),
            ]),
            const SizedBox(height: 25),
            Text('Account', style: readyHeading(21)),
            const SizedBox(height: 12),
            SettingsGroup(children: [
              if (widget.accountIdentity == null) ...[
                SettingsValueRow(label: 'Create an account',
                  onTap: () => _openAccount(AuthPage.register),
                  enabled: !_saving && !_accountOpening, value: ''),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Divider(color: ReadyColors.edge, height: 1)),
                SettingsValueRow(label: 'Log in',
                  onTap: () => _openAccount(AuthPage.login),
                  enabled: !_saving && !_accountOpening, value: ''),
              ] else ...[
                Padding(padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Signed in', style: readyBody(12,
                        color: ReadyColors.secondary)),
                      const SizedBox(height: 3),
                      Text(widget.accountIdentity!.email,
                        style: readyBody(14, weight: FontWeight.w800)),
                    ])),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Divider(color: ReadyColors.edge, height: 1)),
                SettingsValueRow(label: 'Log out',
                  value: '', enabled: !_saving && !_accountOpening, onTap: _logOut),
              ],
            ]),
            if (_lastPermission == NotificationPermissionState.denied ||
                widget.profile.notificationPermission == NotificationPermissionState.denied)
              Padding(padding: const EdgeInsets.only(top: 10),
                child: Text('Notifications are blocked in device settings.',
                  style: readyBody(12.5, color: ReadyColors.secondary))),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: readyBody(13,
                color: const Color(0xFFA32030)))),
            if (widget.onRestartPreview != null ||
                widget.onShowPreviewScenarios != null) ...[
              const SizedBox(height: 26),
              Text('Developer preview', style: readyHeading(19)),
              const SizedBox(height: 7),
              Text('Simulated data, not official.', style: readyBody(12.6,
                  color: ReadyColors.secondary)),
              if (widget.onShowPreviewScenarios != null)
                TextButton.icon(onPressed: widget.onShowPreviewScenarios,
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('App scenarios')),
              if (widget.onShowWeatherScenarios != null)
                TextButton.icon(onPressed: widget.onShowWeatherScenarios,
                  icon: const Icon(Icons.cloud_outlined),
                  label: const Text('Weather scenarios')),
              if (widget.onRestartPreview != null)
                TextButton.icon(onPressed: _saving ? null : widget.onRestartPreview,
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Review onboarding again')),
              if (widget.onResetPreview != null)
                TextButton.icon(onPressed: widget.onResetPreview,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reset preview')),
            ],
            if (_saving) const Padding(padding: EdgeInsets.only(top: 14),
              child: Center(child: LinearProgressIndicator(color: ReadyColors.deepBlue))),
          ],
        ]),
      ))],
    );
  }

  String _levelLabel(String level) {
    switch (level) {
      case 'college': return 'College';
      case 'shs': return 'SHS';
      case 'jhs': return 'JHS';
      default: return level;
    }
  }
}
