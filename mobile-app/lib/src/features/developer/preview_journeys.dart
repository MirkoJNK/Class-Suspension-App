import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../data/home_preview_data.dart';
import '../../config/preview_mode.dart';
import '../../data/profile_store.dart';
import '../../data/settings_store.dart';
import '../../data/school_directory.dart';
import '../../domain/school.dart';
import '../../domain/setup_selection.dart';
import '../../domain/settings_models.dart';
import '../../services/auth_repository.dart';
import '../../services/notification_permission_service.dart';
import '../../theme/ready_theme.dart';
import '../onboarding/onboarding_screen.dart';
import '../settings/settings_screen.dart';

bool get _journeysEnabled => kDebugMode && previewSchoolsEnabled && configuredDirectoryApiBaseUrl.trim().isEmpty;

enum PreviewJourney {
  fresh('Fresh onboarding, permission granted'),
  muted('Muted onboarding'),
  denied('Notification permission denied'),
  unavailable('Notification permission unavailable'),
  directoryRetry('School directory fails then recovers'),
  saveRetry('Onboarding save fails then recovers'),
  settings('Settings and followed schools'),
  settingsRetry('Settings save fails then recovers');
  const PreviewJourney(this.label);
  final String label;
}

/// The actual widgets run against ephemeral service overrides. No production
/// preferences, API calls, OS permission prompts, or real identity creation.
class _MemoryProfile extends ProfileStore {
  _MemoryProfile({required this.muted, required this.failNext});
  bool muted, failNext;
  StudentProfile? value;
  @override Future<StudentProfile?> load() async => value;
  @override Future<void> save(StudentProfile next) async {
    if (failNext) { failNext = false; throw StateError('Simulated save failure'); }
    value = next;
  }
  @override Future<void> clearProfile() async { value = null; }
  @override Future<bool> isAudioMuted() async => muted;
  @override Future<void> setAudioMuted(bool next) async { muted = next; }
}
class _MemorySettings extends SettingsStore {
  _MemorySettings(this.failNext);
  bool failNext;
  SettingsSnapshot? value;
  @override Future<SettingsSnapshot?> load() async => value;
  @override Future<void> save(SettingsSnapshot next) async {
    if (failNext && value != null) { failNext = false; throw StateError('Simulated save failure'); }
    value = next;
  }
  @override Future<void> clear() async { value = null; }
}
class _PreviewPermission extends NotificationPermissionService {
  _PreviewPermission(this.result);
  final NotificationPermissionState result;
  @override Future<NotificationPermissionState> request() async => result;
}
class _PreviewDirectory extends SchoolDirectory {
  _PreviewDirectory(this.failNext) : super(apiUrl: '', previewCatalog: false);
  bool failNext;
  @override Future<List<School>> load() async {
    if (failNext) { failNext = false; throw const DirectoryUnavailable(); }
    return const [
      School(id: 'qa-school', name: 'Test school', sector: SchoolSector.private, campuses: [
        Campus(id: 'qa-main', name: 'Main Campus', city: 'Cebu City', jurisdictionId: '0730600000',
            levels: EducationLevel.values),
        Campus(id: 'qa-annex', name: 'Annex', city: 'Cebu City', jurisdictionId: '0730600000',
            levels: EducationLevel.values),
        Campus(id: 'qa-inactive', name: 'Archived campus', city: 'Cebu City',
            jurisdictionId: '0730600000', levels: [EducationLevel.college],
            active: false),
      ]),
      School(id: 'qa-other', name: 'Test public school', sector: SchoolSector.public, campuses: [
        Campus(id: 'qa-other-main', name: 'Main Campus', city: 'Cebu City',
            jurisdictionId: '0730600000', levels: EducationLevel.values),
      ]),
      School(id: 'qa-mandaue', name: 'Test Mandaue school', sector: SchoolSector.private, campuses: [
        Campus(id: 'qa-mandaue-main', name: 'Main Campus', city: 'Mandaue City',
            jurisdictionId: '0731300000', levels: EducationLevel.values),
      ]),
    ];
  }
}

class PreviewJourneyPicker extends StatefulWidget {
  const PreviewJourneyPicker({super.key});
  @override State<PreviewJourneyPicker> createState() => _PreviewJourneyPickerState();
}
class _PreviewJourneyPickerState extends State<PreviewJourneyPicker> {
  PreviewJourney _mode = PreviewJourney.fresh;
  @override Widget build(BuildContext context) => Scaffold(
    backgroundColor: ReadyColors.canvas,
    appBar: AppBar(backgroundColor: ReadyColors.canvas,
      title: Text('Onboarding & settings', style: readyHeading(21))),
    body: !_journeysEnabled ? const SizedBox.shrink() : ListView(padding: const EdgeInsets.all(20),
        children: [
      Text('Temporary test session.', style: readyBody(13, color: ReadyColors.secondary)),
      const SizedBox(height: 16),
      DropdownButtonFormField<PreviewJourney>(value: _mode, isExpanded: true,
        decoration: const InputDecoration(labelText: 'Condition'),
        items: [for (final mode in PreviewJourney.values) DropdownMenuItem(value: mode,
          child: Text(mode.label, overflow: TextOverflow.ellipsis))],
        onChanged: (mode) { if (mode != null) setState(() => _mode = mode); }),
      const SizedBox(height: 16),
      FilledButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _Journey(mode: _mode))),
        child: const Text('Open test')),
    ]),
  );
}

class _Journey extends StatefulWidget {
  const _Journey({required this.mode});
  final PreviewJourney mode;
  @override State<_Journey> createState() => _JourneyState();
}
class _JourneyState extends State<_Journey> {
  late final _profileStore = _MemoryProfile(muted: widget.mode == PreviewJourney.muted,
    failNext: widget.mode == PreviewJourney.saveRetry);
  late final _settingsStore = _MemorySettings(widget.mode == PreviewJourney.settingsRetry);
  late final _directory = _PreviewDirectory(widget.mode == PreviewJourney.directoryRetry);
  late final _permissions = _PreviewPermission(switch (widget.mode) {
    PreviewJourney.denied => NotificationPermissionState.denied,
    PreviewJourney.unavailable => NotificationPermissionState.unavailable,
    _ => NotificationPermissionState.granted,
  });
  StudentProfile? _profile;
  int _version = 0;
  final _reload = ValueNotifier<int>(0);
  final _inner = GlobalKey<NavigatorState>();
  @override void initState() {
    super.initState();
    if (widget.mode == PreviewJourney.settings || widget.mode == PreviewJourney.settingsRetry) {
      _profile = previewStudent('college');
      _profileStore.value = _profile;
    }
  }
  void _changed(StudentProfile? p) {
    if (!mounted) return;
    setState(() { _profile = p; _profileStore.value = p; if (p == null) _version++; });
  }
  @override void dispose() { _reload.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    if (!_journeysEnabled) return const SizedBox.shrink();
    return Scaffold(backgroundColor: ReadyColors.canvas,
      appBar: AppBar(backgroundColor: ReadyColors.canvas,
        title: Text('Test session', style: readyHeading(21)),
        actions: [TextButton(onPressed: () {
          _inner.currentState?.popUntil((r) => r.isFirst);
          _version++;
          _reload.value++;
        }, child: const Text('Reload'))]),
      body: Navigator(key: _inner, onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) =>
        ValueListenableBuilder<int>(valueListenable: _reload,
          builder: (_, version, __) => _JourneyBody(key: ValueKey(version), owner: this)))),
    );
  }
}

/// The nested Navigator prevents last-follow removal from popping the real
/// application. It reads current state without remounting unrelated routes.
class _JourneyBody extends StatefulWidget {
  const _JourneyBody({super.key, required this.owner});
  final _JourneyState owner;
  @override State<_JourneyBody> createState() => _JourneyBodyState();
}
class _JourneyBodyState extends State<_JourneyBody> {
  @override Widget build(BuildContext context) {
    final owner = widget.owner;
    final profile = owner._profile;
    void change(StudentProfile? value) { owner._changed(value); if (mounted) setState(() {}); }
    return profile == null ? OnboardingScreen(key: ValueKey('intro-${owner._version}'),
      store: owner._profileStore, directory: owner._directory, permissions: owner._permissions,
      authRepository: const UnavailableStudentAuthRepository(), playIntro: true,
      onFinished: change) : SettingsScreen(key: ValueKey('settings-${owner._version}'),
      profile: profile, active: true, store: owner._settingsStore, directory: owner._directory,
      permissions: owner._permissions, authRepository: const UnavailableStudentAuthRepository(),
      onActiveProfile: (value) async => change(value), onNoFollows: () async => change(null));
  }
}
