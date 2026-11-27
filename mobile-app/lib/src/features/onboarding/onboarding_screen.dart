import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/profile_store.dart';
import '../../data/school_directory.dart';
import '../../domain/school.dart';
import '../../domain/setup_selection.dart';
import '../../services/notification_permission_service.dart';
import '../../services/onboarding_audio.dart';
import '../../services/auth_repository.dart';
import '../auth/auth_entry_screen.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/selection_row.dart';
import '../../widgets/soft_cloud.dart';
import '../../widgets/tactile_button.dart';
import 'soft_cloud_intro.dart';

enum _OnboardingStep { welcome, school, campus, level, notifications, completion }

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.store,
    required this.onFinished,
    this.directory,
    this.permissions,
    this.audio,
    this.playIntro = false,
    this.introCloudKey,
    this.completionCloudKey,
    this.flightActive = false,
    this.hideCompletionMascot,
    this.authRepository,
    this.onAuthenticated,
  });
  final ProfileStore store;
  final StudentAuthRepository? authRepository;
  final ValueChanged<StudentIdentity>? onAuthenticated;
  final SchoolDirectory? directory;
  final NotificationPermissionService? permissions;
  final OnboardingAudio? audio;
  final ValueChanged<StudentProfile> onFinished;
  /// Root app uses these solely to measure the actual source and destination.
  final bool playIntro;
  final GlobalKey? introCloudKey;
  final GlobalKey? completionCloudKey;
  final bool flightActive;
  /// Independent source-paint mask controlled by the shared Home flight.
  /// No avatar SVG or face painter survives when the handoff begins.
  final ValueListenable<bool>? hideCompletionMascot;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  final GlobalKey _fallbackIntroKey = GlobalKey();
  GlobalKey get _introKey => widget.introCloudKey ?? _fallbackIntroKey;
  final _selection = SetupSelection();
  final _search = TextEditingController();
  late final SchoolDirectory _directory = widget.directory ?? SchoolDirectory();
  late final NotificationPermissionService _permissions =
      widget.permissions ?? NotificationPermissionService();
  late final OnboardingAudio _audio = widget.audio ?? OnboardingAudio();

  _OnboardingStep _step = _OnboardingStep.welcome;
  int _direction = 1;
  List<School>? _schools;
  bool _loadingDirectory = false;
  bool _directoryError = false;
  bool _saving = false;
  bool _muted = false;
  bool _preferencesReady = false;
  bool _welcomeVoiceStarted = false;
  bool _welcomeVoiceInFlight = false;
  int _welcomeVoiceRequest = 0;
  bool _introDone = false;
  bool _greetingActivated = false;
  bool _silentGreeting = false;
  bool _foreground = true;
  bool _introInterrupted = false;
  bool _firstIntroCueStartedFromGesture = false;
  bool _finishing = false;
  bool _authOpening = false;
  StudentProfile? _completedProfile;
  NotificationPermissionState _notificationOutcome = NotificationPermissionState.notRequested;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _introDone = !widget.playIntro;
    _initializeAudio();
  }

  Future<void> _initializeAudio() async {
    try {
      _muted = await widget.store.isAudioMuted().timeout(const Duration(seconds: 2));
      if (!mounted) return;
      unawaited(_audio.setMuted(_muted).catchError((Object _) {}));
    } catch (_) {
      // If the persisted preference cannot be read, keep this session silent
      // rather than risk surprising a student who previously muted audio.
      if (!mounted) return;
      _muted = true;
      unawaited(_audio.setMuted(true).catchError((Object _) {}));
    }
    if (mounted) {
      setState(() => _preferencesReady = true);
      if (!_muted && !_greetingActivated && !_introDone) {
        try { _audio.prepareGreeting(); } catch (_) {}
      }
      _beginWelcomeVoiceIfReady();
    }
  }

  void _beginWelcomeVoiceIfReady() {
    unawaited(_requestWelcomeVoice());
  }

  /// Welcome narration is optional. A rejected autoplay stays silent and
  /// never changes the approved layout. Explicit unmute remains a real gesture.
  Future<void> _requestWelcomeVoice({bool fromUserGesture = false}) async {
    if (!mounted || !_foreground || !_preferencesReady || !_introDone || _muted ||
        _welcomeVoiceInFlight || _authOpening || _finishing ||
        _step != _OnboardingStep.welcome ||
        ((_welcomeVoiceStarted || _introInterrupted) && !fromUserGesture)) return;
    final request = ++_welcomeVoiceRequest;
    setState(() => _welcomeVoiceInFlight = true);
    bool played = false;
    try {
      played = await _audio.playWelcome(fromUserGesture: fromUserGesture);
    } catch (_) {
      // Audio errors are non-fatal; continue with the same Welcome UI.
    }
    if (!mounted || request != _welcomeVoiceRequest) return;
    final stillOnWelcome = _introDone && !_muted && !_authOpening &&
        !_finishing && _step == _OnboardingStep.welcome;
    setState(() {
      _welcomeVoiceInFlight = false;
      if (stillOnWelcome) {
        if (played) _welcomeVoiceStarted = true;
      }
    });
  }

  void _finishIntro() {
    if (!mounted || _introDone) return;
    setState(() => _introDone = true);
    unawaited(_audio.finishIntroEffects().catchError((Object _) {}));
    if (!_introInterrupted && _foreground) {
      _beginWelcomeVoiceIfReady();
    }
  }

  void _introSound(SoftCloudCue cue) {
    // The first web pop is primed synchronously from the user's entry tap,
    // not replayed a second time at the animated 160ms milestone.
    if (cue == SoftCloudCue.introPopLeft &&
        _firstIntroCueStartedFromGesture) return;
    if (_preferencesReady && !_muted && !_silentGreeting && _foreground && mounted && !_introDone) {
      unawaited(_audio.playCue(cue).catchError((Object _) {}));
    }
  }

  void _activateGreeting() {
    if (_greetingActivated || _introDone || !mounted) return;
    _greetingActivated = true;
    // Unknown stored preference: never emit an intro cue until safe.
    _silentGreeting = !_preferencesReady || _muted || !_foreground;
    if (!_silentGreeting && kIsWeb) {
      _firstIntroCueStartedFromGesture = true;
      unawaited(_audio.primeCueFromGesture(SoftCloudCue.introPopLeft)
        .catchError((Object _) {}));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = _foreground;
    _foreground = state == AppLifecycleState.resumed;
    if (wasForeground && !_foreground) {
      if (_greetingActivated && !_introDone) {
        _silentGreeting = true;
        _introInterrupted = true;
      }
      ++_welcomeVoiceRequest;
      if (mounted) setState(() {
        _welcomeVoiceInFlight = false;
      });
      unawaited(_audio.stop());
    }
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    setState(() {
      _muted = next;
      if (next) {
        ++_welcomeVoiceRequest;
        _welcomeVoiceInFlight = false;
      }
    });
    // setMuted updates the player's mute gate synchronously. On the Welcome
    // screen, initiate playback before yielding the user's tap to an awaited
    // preference write, especially for stricter mobile browser audio gates.
    final muteChange = _audio.setMuted(next);
    if (!next && _step == _OnboardingStep.welcome) {
      _welcomeVoiceStarted = false;
      unawaited(_requestWelcomeVoice(fromUserGesture: true));
    }
    await muteChange;
    try { await widget.store.setAudioMuted(next); } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Sound preference could not be saved.'),
      ));
    }
    if (mounted && !next && _step != _OnboardingStep.welcome) {
      unawaited(_audio.onScreenEntered(_audioStep));
    }
  }

  String get _audioStep => switch (_step) {
    _OnboardingStep.welcome => 'welcome',
    _OnboardingStep.school => 'school',
    _OnboardingStep.campus => 'campus',
    _OnboardingStep.level => 'education',
    _OnboardingStep.notifications => 'notifications',
    _OnboardingStep.completion => 'completion',
  };

  Future<void> _fetchDirectory() async {
    if (_loadingDirectory) return;
    setState(() { _loadingDirectory = true; _directoryError = false; });
    try {
      final schools = await _directory.load();
      if (!mounted) return;
      setState(() { _schools = schools; _loadingDirectory = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _directoryError = true; _loadingDirectory = false; });
    }
  }

  void _navigateTo(_OnboardingStep step, {required bool forward}) {
    if (_saving || _finishing || !_introDone || step == _step) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _direction = forward ? 1 : -1;
      _step = step;
      ++_welcomeVoiceRequest;
      _welcomeVoiceInFlight = false;
      if (step == _OnboardingStep.welcome) {
        _welcomeVoiceStarted = false;
        _introInterrupted = false;
      }
    });
    if (step == _OnboardingStep.welcome) {
      _beginWelcomeVoiceIfReady();
    } else {
      unawaited(_audio.onScreenEntered(_audioStep));
    }
    if (step == _OnboardingStep.school && _schools == null && !_loadingDirectory) {
      unawaited(_fetchDirectory());
    }
  }

  void _back() {
    if (_saving || _finishing || !_introDone) return;
    final destination = switch (_step) {
      _OnboardingStep.school => _OnboardingStep.welcome,
      _OnboardingStep.campus => _OnboardingStep.school,
      _OnboardingStep.level => _OnboardingStep.campus,
      _OnboardingStep.notifications => _OnboardingStep.level,
      _ => null,
    };
    if (destination != null) _navigateTo(destination, forward: false);
  }

  bool get _canAdvance => switch (_step) {
    _OnboardingStep.welcome => true,
    _OnboardingStep.school => _selection.canContinueFromSchool,
    _OnboardingStep.campus => _selection.canContinueFromCampus,
    _OnboardingStep.level => _selection.canContinueFromLevel,
    _OnboardingStep.notifications => _selection.isValid,
    _OnboardingStep.completion => _completedProfile != null,
  };

  String get _buttonLabel => switch (_step) {
    _OnboardingStep.welcome => 'Get started',
    _OnboardingStep.completion => "Let's go!",
    _ => 'Continue',
  };

  /// A pushed route preserves the exact current step and selection. Stop the
  /// two existing audio channels without disposing them, so returning to
  /// completion still permits the original silent Let's go! flight.
  Future<void> _openAccount(AuthPage initialPage) async {
    if (_authOpening || _saving || _finishing || !_introDone) return;
    setState(() {
      _authOpening = true;
      ++_welcomeVoiceRequest;
      _welcomeVoiceInFlight = false;
    });
    try {
      await _audio.stop();
      if (!mounted) return;
      final identity = await openStudentAuth(context,
        repository: widget.authRepository ?? const UnavailableStudentAuthRepository(),
        initialPage: initialPage);
      if (identity != null && mounted) widget.onAuthenticated?.call(identity);
    } finally {
      if (mounted) setState(() => _authOpening = false);
    }
    // Deliberately do not replay narration or intro on route return.
  }

  Future<void> _continue() async {
    if (!_canAdvance || _saving || _finishing || !_introDone) return;
    // The entire completion action is silent, including platform selection
    // feedback. Other onboarding steps keep their familiar tactile cue.
    if (_step != _OnboardingStep.completion) {
      HapticFeedback.selectionClick();
      unawaited(_audio.continueSound());
    }
    switch (_step) {
      case _OnboardingStep.welcome:
        _navigateTo(_OnboardingStep.school, forward: true);
      case _OnboardingStep.school:
        _navigateTo(_OnboardingStep.campus, forward: true);
      case _OnboardingStep.campus:
        _navigateTo(_OnboardingStep.level, forward: true);
      case _OnboardingStep.level:
        _navigateTo(_OnboardingStep.notifications, forward: true);
      case _OnboardingStep.notifications:
        await _saveProfile();
      case _OnboardingStep.completion:
        final saved = _completedProfile;
        if (saved == null) return;
        setState(() => _finishing = true);
        // Permanently close the previous onboarding sound session BEFORE
        // showing Home. This also cancels in-flight voice/effect play tasks;
        // a plain stop() alone could race with a pending browser play().
        await _audio.endForHome();
        if (mounted) widget.onFinished(saved);
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _saving = true);
    try {
      final outcome = _selection.notificationRequested
          ? await _permissions.request()
          : NotificationPermissionState.notRequested;
      final profile = _selection.commit(notificationPermission: outcome);
      await widget.store.save(profile);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _completedProfile = profile;
        _notificationOutcome = outcome;
      });
      _navigateTo(_OnboardingStep.completion, forward: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('We couldn\'t save your choices. Please try again.'),
      ));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    // The app root owns an injected shared audio service until landing; direct
    // standalone onboarding instances still own and dispose their own service.
    if (widget.audio == null) unawaited(_audio.dispose());
    super.dispose();
  }

  int get _progressIndex => switch (_step) {
    _OnboardingStep.school => 0,
    _OnboardingStep.campus => 1,
    _OnboardingStep.level => 2,
    _OnboardingStep.notifications => 3,
    _ => -1,
  };

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final compact = media.size.height - media.viewInsets.bottom < 640;
    final content = PopScope(
      canPop: !_finishing && _introDone &&
        (_step == _OnboardingStep.welcome || _step == _OnboardingStep.completion),
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _back(); },
      child: Scaffold(
        backgroundColor: ReadyColors.canvas,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: media.size.width < 350 ? 18 : 24),
            child: Column(children: [
              SizedBox(height: 56, child: _topBar()),
              Expanded(child: LayoutBuilder(builder: (context, constraints) {
                final isWelcome = _step == _OnboardingStep.welcome;
                final isCompletion = _step == _OnboardingStep.completion;
                final frameHeight = isWelcome || isCompletion
                    ? (constraints.maxHeight * (compact ? .43 : .48)).clamp(130.0, 320.0)
                    : (compact ? 100.0 : 145.0);
                final avatarWidth = isWelcome || isCompletion
                    ? (constraints.maxWidth * .70).clamp(145.0, 278.0)
                    : (compact ? 94.0 : 118.0);
                return Column(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeInOutCubic,
                    height: frameHeight,
                    alignment: Alignment.center,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: avatarWidth),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeInOutCubic,
                      builder: (context, animatedWidth, _) => SizedBox(
                        key: isWelcome ? _introKey
                            : isCompletion ? widget.completionCloudKey : null,
                        width: animatedWidth,
                        height: animatedWidth * (140 / 160),
                        child: isCompletion && widget.hideCompletionMascot != null
                          ? ValueListenableBuilder<bool>(
                              valueListenable: widget.hideCompletionMascot!,
                              builder: (context, hidden, _) =>
                                (hidden || widget.flightActive)
                                  // SizedBox removes ALL original mascot paint,
                                  // including its face and blink overlay. The
                                  // outer keyed box still supplies geometry.
                                  ? const SizedBox.expand()
                                  : SoftCloud(width: animatedWidth,
                                      celebrate: true),
                            )
                          : isCompletion && widget.flightActive
                            ? const SizedBox.expand()
                            : Opacity(
                                opacity: isWelcome && !_introDone ? 0 : 1,
                                child: SoftCloud(
                                  width: animatedWidth,
                                  interactive: isWelcome && _introDone,
                                  celebrate: isCompletion,
                                  pauseMotion: isWelcome && !_introDone,
                                ),
                              ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      reverseDuration: const Duration(milliseconds: 250),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, if (current != null) current],
                      ),
                      transitionBuilder: (child, animation) {
                        final incoming = child.key == ValueKey(_step);
                        final dx = (incoming ? 1.0 : -1.0) * _direction * .08;
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(begin: Offset(dx, 0), end: Offset.zero)
                                .animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: _stepContent(),
                      ),
                    ),
                  ),
                ]);
              })),
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 17),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TactileButton(
                    label: _buttonLabel,
                    busy: _saving,
                    onPressed: _canAdvance && !_saving && !_finishing &&
                      !_authOpening && _introDone ? _continue : null,
                  ),
                  if (_step == _OnboardingStep.welcome ||
                      _step == _OnboardingStep.completion) ...[
                    const SizedBox(height: 7),
                    TextButton(
                      onPressed: _introDone && !_saving && !_finishing && !_authOpening ?
                        () => _openAccount(_step == _OnboardingStep.welcome
                          ? AuthPage.login : AuthPage.register) : null,
                      child: Text(_step == _OnboardingStep.welcome
                          ? 'Already have an account? Log in'
                          : 'Create an account',
                        style: readyBody(14, color: ReadyColors.deepBlue,
                          weight: FontWeight.w800)),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
    return Stack(children: [
      ExcludeFocus(excluding: !_introDone || widget.flightActive,
        child: ExcludeSemantics(excluding: !_introDone || widget.flightActive,
          child: AbsorbPointer(absorbing: !_introDone || widget.flightActive || _finishing,
            child: content))),
      if (!_introDone && widget.playIntro)
        Positioned.fill(child: SoftCloudIntro(
          welcomeMascotKey: _introKey,
          onGreeting: _activateGreeting,
          onComplete: _finishIntro, onCue: _introSound,
        )),
    ]);
  }

  Widget _topBar() {
    final step = _progressIndex;
    return Row(children: [
      if (step >= 0) ...[
        IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _saving ? null : _back,
          tooltip: 'Previous step',
          color: ReadyColors.ink,
        ),
        const SizedBox(width: 4),
        Expanded(child: Row(children: List.generate(4, (index) => Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index == 3 ? 0 : 5),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 210),
              curve: Curves.easeOutCubic,
              height: 5,
              decoration: BoxDecoration(
                color: index <= step ? ReadyColors.deepBlue : ReadyColors.lightTrack,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        )))),
        const SizedBox(width: 11),
        Text('${step + 1} of 4', style: readyBody(12, color: ReadyColors.secondary,
          weight: FontWeight.w700)),
      ] else ...[
        const SizedBox(width: 8),
        Expanded(child: Text('Ready to Go', style: readyHeading(19))),
      ],
      const SizedBox(width: 7),
      IconButton(
        tooltip: _muted ? 'Turn voice on' : 'Mute onboarding voice',
        onPressed: _toggleMute,
        icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
        color: ReadyColors.secondary,
      ),
    ]);
  }

  Widget _stepContent() => switch (_step) {
    _OnboardingStep.welcome => _welcome(),
    _OnboardingStep.school => _school(),
    _OnboardingStep.campus => _campus(),
    _OnboardingStep.level => _education(),
    _OnboardingStep.notifications => _notifications(),
    _OnboardingStep.completion => _completion(),
  };

  Widget _welcome() => SingleChildScrollView(
    child: Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
      Text('Hey there, ready to go?', textAlign: TextAlign.center,
        style: readyHeading(32)),
      const SizedBox(height: 14),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 315),
        child: Text('Get class updates and suspension announcements for your school.',
          style: readyBody(16, color: ReadyColors.secondary),
          textAlign: TextAlign.center),
      ),
      ]),
    ),
  );

  Widget _question(String question, {String? contextLine}) => Column(children: [
    Text(question, style: readyHeading(27), textAlign: TextAlign.center),
    if (contextLine != null) ...[
      const SizedBox(height: 9),
      Text(contextLine, style: readyBody(13, color: ReadyColors.secondary,
        weight: FontWeight.w600), textAlign: TextAlign.center,
        maxLines: 2, overflow: TextOverflow.ellipsis),
    ],
    const SizedBox(height: 18),
  ]);

  Widget _school() {
    final filtered = (_schools ?? []).where((school) =>
      school.name.toLowerCase().contains(_search.text.trim().toLowerCase())).toList();
    return Column(children: [
      _question('Which school do you attend?'),
      TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search_rounded),
          hintText: 'Search for your school',
        ),
      ),
      const SizedBox(height: 13),
      Expanded(child: _loadingDirectory
        ? const Center(child: CircularProgressIndicator(color: ReadyColors.deepBlue))
        : _directoryError
          ? _inlineState('Unable to load schools right now.', 'Try again', _fetchDirectory)
          : _schools == null
            ? const SizedBox.shrink()
            : filtered.isEmpty
              ? _inlineState(_search.text.isEmpty
                  ? 'No supported schools were returned.' : 'No matching schools found.')
              : ListView.separated(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 9),
                  itemBuilder: (context, index) {
                    final school = filtered[index];
                    return SelectionRow(
                      key: ValueKey(school.id),
                      label: school.name,
                      selected: _selection.school?.id == school.id,
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        setState(() => _selection.chooseSchool(school));
                        HapticFeedback.selectionClick();
                      },
                    );
                  },
                )),
    ]);
  }

  Widget _campus() {
    final school = _selection.school;
    final campuses = school?.campuses.where((c) => c.active).toList() ?? <Campus>[];
    return Column(children: [
      _question('Which campus do you attend?', contextLine: school?.name),
      Expanded(child: campuses.isEmpty
        ? _inlineState('No available campuses for this school.')
        : ListView.separated(
          padding: const EdgeInsets.only(bottom: 8),
          itemCount: campuses.length,
          separatorBuilder: (_, __) => const SizedBox(height: 9),
          itemBuilder: (context, i) => SelectionRow(
            key: ValueKey(campuses[i].id),
            label: campuses[i].name,
            selected: _selection.campus?.id == campuses[i].id,
            onTap: () {
              setState(() => _selection.chooseCampus(campuses[i]));
              HapticFeedback.selectionClick();
            },
          ),
        )),
    ]);
  }

  Widget _education() {
    final levels = _selection.campus?.levels ?? <EducationLevel>[];
    final contextLine = _selection.school != null && _selection.campus != null
      ? '${_selection.school!.name} — ${_selection.campus!.name}' : null;
    return SingleChildScrollView(child: Column(children: [
      _question("What's your education level?", contextLine: contextLine),
      LayoutBuilder(builder: (context, box) {
        // Compact row on typical phones, wrapping when accessibility text needs room.
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        final wrap = box.maxWidth < 320 || scale > 1.5;
        return Wrap(
          spacing: 9, runSpacing: 9,
          alignment: WrapAlignment.center,
          children: levels.map((level) {
            final selected = _selection.level == level;
            return SizedBox(
              width: wrap ? (box.maxWidth - 9) / 2 :
                (box.maxWidth - 9 * (levels.length - 1)) / levels.length,
              child: Semantics(
                button: true,
                selected: selected,
                label: level.accessibleLabel,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 210),
                  decoration: BoxDecoration(
                    color: selected ? ReadyColors.selected : ReadyColors.surface,
                    border: Border.all(
                      color: selected ? ReadyColors.blue : ReadyColors.edge,
                      width: selected ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Material(color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(15),
                      onTap: () {
                        setState(() => _selection.chooseLevel(level));
                        HapticFeedback.selectionClick();
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 55),
                        child: Center(child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                          child: Text(level.shortLabel, style: readyBody(15,
                            weight: FontWeight.w800), textAlign: TextAlign.center),
                        )),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      }),
    ]));
  }

  Widget _notifications() => SingleChildScrollView(child: Column(children: [
    _question('Want to stay updated?'),
    ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Text('Get notified about class announcements and suspensions.',
        style: readyBody(15, color: ReadyColors.secondary), textAlign: TextAlign.center),
    ),
    const SizedBox(height: 24),
    DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: ReadyColors.edge),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Class notifications', style: readyBody(16, weight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(_selection.notificationRequested ? 'Preference on' : 'Preference off',
                style: readyBody(13, color: ReadyColors.secondary)),
            ],
          )),
          Semantics(label: 'Class notifications', child: Switch.adaptive(
            value: _selection.notificationRequested,
            activeTrackColor: ReadyColors.deepBlue,
            onChanged: (value) => setState(() {
              _selection.notificationRequested = value;
            }),
          )),
        ]),
      ),
    ),
    const SizedBox(height: 14),
    Text('You can change this later in Settings.',
      style: readyBody(13, color: ReadyColors.secondary), textAlign: TextAlign.center),
  ]));

  Widget _completion() => SingleChildScrollView(child: Column(children: [
    Text("You're all set!", style: readyHeading(32), textAlign: TextAlign.center),
    const SizedBox(height: 14),
    Text('Ready to Go is set up for your school.',
      style: readyBody(16, color: ReadyColors.secondary), textAlign: TextAlign.center),
    if (_completedProfile?.notificationsRequested == true &&
        _notificationOutcome != NotificationPermissionState.granted) ...[
      const SizedBox(height: 18),
      Text('Notifications are not enabled on this device. You can update your permission in Settings.',
        style: readyBody(13, color: ReadyColors.secondary), textAlign: TextAlign.center),
    ],
  ]));

  Widget _inlineState(String message, [String? action, VoidCallback? onPressed]) {
    return Center(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, style: readyBody(15, color: ReadyColors.secondary),
          textAlign: TextAlign.center),
        if (action != null && onPressed != null) ...[
          const SizedBox(height: 10),
          TextButton(onPressed: onPressed,
            child: Text(action, style: readyBody(15,
              weight: FontWeight.w800, color: ReadyColors.deepBlue))),
        ],
      ],
    ));
  }
}
