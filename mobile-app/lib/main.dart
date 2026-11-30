import 'dart:async';
import 'package:flutter/material.dart';
import 'src/data/profile_store.dart';
import 'src/data/settings_store.dart';
import 'src/data/school_directory.dart';
import 'src/data/preview_school_catalog.dart';
import 'src/config/preview_mode.dart';
import 'src/domain/setup_selection.dart';
import 'src/features/home/home_screen.dart';
import 'src/features/onboarding/onboarding_screen.dart';
import 'src/features/onboarding/onboarding_finish_flight.dart';
import 'src/services/onboarding_audio.dart';
import 'src/services/auth_repository.dart';
import 'src/services/firebase_student_auth_repository.dart';
import 'src/services/student_push_notifications.dart';
import 'src/theme/ready_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final authRepository = await FirebaseStudentAuthRepository.initialize();
  runApp(ReadyToGoApp(authRepository: authRepository,
    pushNotifications: StudentPushNotifications.initialize()));
}

class ReadyToGoApp extends StatefulWidget {
  const ReadyToGoApp({super.key, this.store, this.directory, this.audio,
    this.settingsStore, this.authRepository, this.pushNotifications});
  final StudentAuthRepository? authRepository;
  final StudentPushNotifications? pushNotifications;
  final ProfileStore? store;
  final SettingsStore? settingsStore;
  // Optional injections allow genuine root-transition widget regression tests.
  final SchoolDirectory? directory;
  final OnboardingAudio? audio;

  @override
  State<ReadyToGoApp> createState() => _ReadyToGoAppState();
}

class _ReadyToGoAppState extends State<ReadyToGoApp>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final ProfileStore _store = widget.store ?? ProfileStore();
  late final SettingsStore _settingsStore = widget.settingsStore ??
      SettingsStore(onChanged: widget.pushNotifications?.update);
  late final StudentAuthRepository _authRepository =
    widget.authRepository ?? const UnavailableStudentAuthRepository();
  StudentIdentity? _accountIdentity;
  int _authChange = 0;

  void _authenticated(StudentIdentity identity) {
    _authChange++;
    if (mounted) setState(() => _accountIdentity = identity);
    unawaited(_syncPushSettings());
    // Account storage/synchronization is a separate backend-owned contract.
    // Existing local follows remain guest-local; never label them as synced.
  }

  Future<void> _signOut() async {
    _authChange++;
    try {
      await widget.pushNotifications?.unregister();
    } catch (_) {
      // An unavailable push service must not prevent account sign-out.
    }
    await _authRepository.signOut();
    if (mounted) setState(() => _accountIdentity = null);
  }
  late Future<StudentProfile?> _initialProfile = _store.load();
  // A fresh audio session is used after an explicit developer-only onboarding reset.
  // Once Let's go! is tapped, the previous session is permanently silent.
  late OnboardingAudio _onboardingAudio = widget.audio ?? OnboardingAudio();
  late final AnimationController _flight;

  // Keys measure the *real rendered* cloud centers, not device-dependent guesses.
  final GlobalKey _stageKey = GlobalKey(debugLabel: 'readyStage');
  final GlobalKey _welcomeCloudKey = GlobalKey(debugLabel: 'welcomeCloud');
  final GlobalKey _completionCloudKey = GlobalKey(debugLabel: 'completionCloud');
  final GlobalKey _homeCloudKey = GlobalKey(debugLabel: 'homeCloudTarget');

  bool _previewReselecting = false;
  StudentProfile? _finished;
  StudentProfile? _flightProfile;
  Rect? _startRect;
  Rect? _landingRect;
  // The notifier reaches the completion avatar independently of any
  // AnimatedBuilder child caching. Its complete SVG/face is removed from the
  // paint tree before the root overlay begins flying.
  final ValueNotifier<bool> _maskCompletionMascot = ValueNotifier(false);

  bool get _launching => _flightProfile != null && _finished == null;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreAccount());
    WidgetsBinding.instance.addObserver(this);
    _flight = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1130),
    )..addStatusListener((state) {
        if (state == AnimationStatus.completed) _completeFlight();
      });
  }

  Future<void> _restoreAccount() async {
    final change = _authChange;
    try {
      final identity = await _authRepository.restoreSession();
      if (mounted && change == _authChange && identity != null) {
        setState(() => _accountIdentity = identity);
        unawaited(_syncPushSettings());
      }
    } catch (_) {
      // Guest startup remains usable when the auth service cannot restore a session.
    }
  }

  Future<void> _syncPushSettings() async {
    final push = widget.pushNotifications;
    if (push == null) return;
    final change = _authChange;
    try {
      final settings = await _settingsStore.load();
      if (mounted && change == _authChange && settings != null) {
        push.update(settings);
      }
    } catch (_) {
      // Invalid local settings can be recovered from the existing UI.
    }
  }

  Rect? _measure(GlobalKey key) {
    final root = _stageKey.currentContext?.findRenderObject();
    final target = key.currentContext?.findRenderObject();
    if (root is! RenderBox || target is! RenderBox ||
        !root.hasSize || !target.hasSize) return null;
    // Use common global screen coordinates, then translate to our root Stack.
    final offset = target.localToGlobal(Offset.zero) - root.localToGlobal(Offset.zero);
    return offset & target.size;
  }

  bool _reduceMotion() {
    final ctx = _stageKey.currentContext;
    final media = ctx == null ? null : MediaQuery.maybeOf(ctx);
    return (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
  }

  /// Profile was already successfully persisted before this is called.
  void _startHomeFlight(StudentProfile saved) {
    if (_launching || _finished != null) return;
    if (_reduceMotion()) {
      _finishWithoutAnimation(saved);
      return;
    }
    final source = _measure(_completionCloudKey);
    if (source == null) {
      _finishWithoutAnimation(saved);
      return;
    }
    _startRect = source;
    // Synchronously suppress the entire original completion mascot, not just
    // its outline. The traveling overlay paints the only visible SVG.
    _maskCompletionMascot.value = true;
    setState(() => _flightProfile = saved);
    // The measured source scene unmounts immediately. Home mounts behind the
    // traveling original SVG; its destination mascot stays visually hidden.
    // This prevents an orphaned face-only painter from surviving a crossfade.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_launching) return;
      final destination = _measure(_homeCloudKey);
      if (destination == null || _reduceMotion()) {
        _finishWithoutAnimation(saved);
        return;
      }
      setState(() {
        _landingRect = destination;
      });
      _flight.forward(from: 0);
    });
  }

  void _finishWithoutAnimation(StudentProfile saved) {
    if (!mounted) return;
    _flight.stop();
    setState(() {
      _finished = saved;
      _previewReselecting = false;
      _flightProfile = null;
      _startRect = null;
      _landingRect = null;
    });
    _maskCompletionMascot.value = false;
  }

  void _completeFlight() {
    final saved = _flightProfile;
    if (saved == null || !mounted) return;
    _finishWithoutAnimation(saved);
  }

  void _retryLoad() => setState(() { _initialProfile = _store.load(); });

  Future<void> _restartPreview() async {
    if (!previewSchoolsEnabled) return;
    await _store.clearProfile();
    await _settingsStore.clear();
    if (!mounted) return;
    _flight.stop();
    _maskCompletionMascot.value = false;
    // The previous onboarding audio players have been disposed at completion.
    // A preview reset begins a brand-new first-time setup and audio session.
    await _onboardingAudio.dispose();
    _onboardingAudio = OnboardingAudio();
    setState(() {
      _finished = null;
      _previewReselecting = false;
      _flightProfile = null;
      _startRect = null;
      _landingRect = null;
      _initialProfile = Future<StudentProfile?>.value(null);
    });
  }

  /// Commit a new currently viewed campus through the legacy profile store,
  /// so the existing Home/Feed/Weather pipeline continues to receive one
  /// correctly scoped StudentProfile. Other follows remain in SettingsStore.
  Future<void> _onActiveProfile(StudentProfile value) async {
    await _store.save(value);
    if (!mounted) return;
    setState(() => _finished = value);
  }

  /// The last follow was removed. Do not render a fake status for a null
  /// profile; return the student to a genuine setup path instead.
  Future<void> _onNoFollows() async {
    await _store.clearProfile();
    await _onboardingAudio.dispose();
    _onboardingAudio = OnboardingAudio();
    if (!mounted) return;
    _flight.stop();
    _maskCompletionMascot.value = false;
    setState(() {
      _finished = null;
      _previewReselecting = false;
      _flightProfile = null;
      _startRect = null;
      _landingRect = null;
      _initialProfile = Future<StudentProfile?>.value(null);
    });
  }

  Future<void> _resetBadProfile() async {
    try {
      await _store.clearProfile();
      await _settingsStore.clear();
      if (mounted) setState(() { _initialProfile = Future.value(null); });
    } catch (_) {
      if (mounted) _retryLoad();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _accountIdentity != null) {
      unawaited(_syncPushSettings());
    }
    // Do not leave a suspended flight / hidden mascot after backgrounding.
    if (_launching && (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached)) {
      _completeFlight();
    }
  }

  @override
  void didChangeMetrics() {
    // A viewport rotation mid-flight invalidates the measured screen rects.
    if (_launching) _completeFlight();
  }

  @override
  void dispose() {
    widget.pushNotifications?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _flight.dispose();
    _maskCompletionMascot.dispose();
    unawaited(_onboardingAudio.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ready to Go',
      debugShowCheckedModeBanner: false,
      theme: readyTheme(),
      home: FutureBuilder<StudentProfile?>(
        future: _initialProfile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && _finished == null) {
            return const Scaffold(body: Center(
              child: CircularProgressIndicator(color: ReadyColors.deepBlue)));
          }
          if (snapshot.hasError && _finished == null) {
            return Scaffold(body: SafeArea(child: Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Unable to read your saved settings',
                  style: readyHeading(24), textAlign: TextAlign.center),
                const SizedBox(height: 18),
                TextButton(onPressed: _retryLoad, child: const Text('Try again')),
                TextButton(onPressed: _resetBadProfile,
                  child: const Text('Set up again')),
              ]),
            ))));
          }
          final candidateProfile = _finished ?? _flightProfile ?? snapshot.data;
          final previewChoiceUnavailable = previewSchoolsEnabled &&
              candidateProfile != null &&
              PreviewSchoolCatalog.isKnownFixtureSchool(candidateProfile.schoolId) &&
              !PreviewSchoolCatalog.isSelectable(candidateProfile.schoolId,
                candidateProfile.campusId, candidateProfile.educationLevel);
          final profile = (_previewReselecting || previewChoiceUnavailable)
            ? _flightProfile ?? _finished : candidateProfile;
          // Critical visual ownership rule: during the Home flight the entire
          // outgoing onboarding scene is UNMOUNTED. Earlier versions merely
          // faded the scene while the traveler painted above it; an orphaned
          // face/painter could remain visible beneath the traveler on Chrome.
          // The source rect was measured BEFORE _flightProfile was assigned,
          // so retaining old onboarding paint isn't needed for the flight.
          final onboardingVisible = _finished == null &&
              (snapshot.data == null || _previewReselecting) && !_launching;
          // Keep the same Stack/tree throughout the handoff so Home's mounted
          // state/data work survives the end of the traveling overlay.
          return Stack(key: _stageKey, fit: StackFit.expand, children: [
            if (profile != null)
              ExcludeSemantics(excluding: _launching, child: HomeScreen(
                key: const ValueKey('mainHome'),
                profile: profile,
                landingCloudKey: _homeCloudKey,
                handoffLanding: _launching,
                onRestartPreview: previewSchoolsEnabled ? _restartPreview : null,
                settingsStore: _settingsStore,
                directory: widget.directory,
                onActiveProfile: _onActiveProfile,
                onNoFollows: _onNoFollows,
                authRepository: _authRepository,
                accountIdentity: _accountIdentity,
                onAuthenticated: _authenticated,
                onSignOut: _signOut,
              ))
            else if (previewChoiceUnavailable && !_previewReselecting)
              Scaffold(backgroundColor: ReadyColors.canvas,
                body: SafeArea(child: Center(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Padding(padding: const EdgeInsets.all(25),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Choose your campus again',
                        style: readyHeading(26), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      Text('Your previous campus or education level is no longer '
                        'available in this preview. Your saved choice is kept '
                        'until you complete a new selection.',
                        textAlign: TextAlign.center),
                      const SizedBox(height: 20),
                      FilledButton(onPressed: () => setState(() =>
                          _previewReselecting = true),
                        child: const Text('Choose school and campus')),
                    ]))))),
              )
            else
              const SizedBox.shrink(key: ValueKey('noHome')),
            if (onboardingVisible)
              OnboardingScreen(
                key: const ValueKey('initialOnboarding'),
                store: _store,
                directory: widget.directory,
                audio: _onboardingAudio,
                playIntro: snapshot.data == null && !_previewReselecting,
                introCloudKey: _welcomeCloudKey,
                completionCloudKey: _completionCloudKey,
                flightActive: _launching,
                hideCompletionMascot: _maskCompletionMascot,
                onFinished: _startHomeFlight,
                authRepository: _authRepository,
                onAuthenticated: _authenticated,
              )
            else
              const SizedBox.shrink(key: ValueKey('noOnboarding')),
            // The future Home is already mounted, but remains untappable until
            // the single traveling mascot has finished landing.
            if (_launching)
              const Positioned.fill(child: AbsorbPointer(
                absorbing: true, child: ColoredBox(color: Colors.transparent))),
            if (_launching && _startRect != null)
              Positioned.fill(child: AnimatedBuilder(
                animation: _flight,
                builder: (context, _) => SoftCloudHomeFlight(
                  progress: _flight.value,
                  start: _startRect!,
                  destination: _landingRect ?? _startRect!,
                  reduceMotion: _reduceMotion(),
                ),
              )),
          ]);
        },
      ),
    );
  }
}
