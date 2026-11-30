import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import '../announcements/announcement_details_screen.dart';
import '../feed/feed_screen.dart';
import '../../config/preview_mode.dart';
import '../../data/home_data_source.dart';
import '../../data/open_meteo_weather_repository.dart';
import '../weather/weather_screen.dart';
import '../../data/home_preview_data.dart';
import '../../data/settings_store.dart';
import '../../domain/settings_models.dart';
import '../../data/preview_school_catalog.dart';
import '../../data/weather_preview_scenarios.dart';
import '../../data/school_directory.dart';
import '../settings/settings_screen.dart';
import '../../services/auth_repository.dart';
import '../../domain/home_models.dart';
import '../../domain/setup_selection.dart';
import '../../domain/school.dart';
import '../developer/compact_preview_page.dart';
import '../../data/compact_preview.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/living_illustrations.dart';
import '../../widgets/soft_cloud.dart';
import 'home_ui_parts.dart';

/// Approved Home replaces only Stage 1's temporary placeholder. The accepted
/// six-screen onboarding source, media and persistence remain unchanged.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.profile, this.dataSource,
    this.cache, this.onRestartPreview, this.landingCloudKey,
    this.handoffLanding = false, this.weatherController, this.settingsStore,
    this.directory, this.onActiveProfile, this.onNoFollows,
    this.authRepository, this.accountIdentity, this.onAuthenticated, this.onSignOut});
  final StudentProfile profile;
  final StudentAuthRepository? authRepository;
  final StudentIdentity? accountIdentity;
  final ValueChanged<StudentIdentity>? onAuthenticated;
  final Future<void> Function()? onSignOut;
  final SettingsStore? settingsStore;
  final SchoolDirectory? directory;
  final Future<void> Function(StudentProfile)? onActiveProfile;
  final Future<void> Function()? onNoFollows;
  final HomeDataSource? dataSource;
  final HomeCacheStore? cache;
  final Future<void> Function()? onRestartPreview;
  /// Optional live geometry / visibility hook, used only by first setup.
  final GlobalKey? landingCloudKey;
  final bool handoffLanding;
  /// Optional injection for deterministic Weather tests.
  final CampusWeatherController? weatherController;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final PageController _pages = PageController();
  final GlobalKey<FeedScreenState> _feedKey = GlobalKey<FeedScreenState>();
  final ScrollController _homeScroll = ScrollController();
  final ValueNotifier<double> _pull = ValueNotifier(0);
  HomePreviewScenario _preview = HomePreviewScenario.ongoing;
  AppPreset _appPreset = AppPreset.empty;
  PreviewControls _previewControls = PreviewControls();
  List<HomeNotice>? _previewRecords;
  String? _previewActiveId;
  bool _manualFollow = false;
  bool _initialRank = true;
  Map<String, HomeStatus> _rankStatuses = {};
  DateTime _previewTime = defaultPreviewTime(HomePreviewScenario.ongoing);
  List<FollowedCampus> get _follows {
    final saved = _savedFollows?.follows ?? [FollowedCampus.fromProfile(widget.profile)];
    // Archived debug entries remain in Settings for explicit reselection,
    // but must not trap valid follows behind an invalid swipe destination.
    if (!_isPreview) return saved;
    return saved.where((f) => !PreviewSchoolCatalog.isKnownFixtureSchool(f.schoolId) ||
      PreviewSchoolCatalog.isSelectable(f.schoolId, f.campusId, f.educationLevel)).toList();
  }
  List<FollowedCampus> get _rankedFollows => _gestureOrder ?? rankFollows(_follows,
      _rankStatuses, _viewNow);
  StudentProfile get _viewProfile {
    final selected = _isPreview ? _follows.where((f) => f.id == _previewActiveId).firstOrNull : null;
    final profile = selected?.asProfile(widget.profile) ?? widget.profile;
    return _isPreview ? previewDirectoryProfile(profile) : profile;
  }
  DateTime get _viewNow => _isPreview ? _previewTime : DateTime.now();
  WeatherPreviewScenario _weatherScene = WeatherPreviewScenario.sunnyDay;
  final Set<String> _recoveredWeather = {};
  final Map<String, int> _campusWeatherCodes = {};
  String _locationKey(StudentProfile p) => '${p.schoolId}/${p.campusId}';
  void _assignCampusWeather() {
    const codes = [0, 61, 95, 2, 65, 3];
    for (final f in _follows) {
      final key = '${f.schoolId}/${f.campusId}';
      _campusWeatherCodes.putIfAbsent(key, () => codes[_campusWeatherCodes.length % codes.length]);
    }
  }
  int get _followCount => _rankedFollows.length;
  int get _followIndex => _rankedFollows.indexWhere((f) => f.id == FollowedCampus.fromProfile(_viewProfile).id);
  late final SettingsStore _followStore = widget.settingsStore ?? SettingsStore();
  SettingsSnapshot? _savedFollows;
  bool _switchingFollow = false;
  double _heroSwipeDistance = 0;
  List<FollowedCampus>? _gestureOrder;
  String? _gestureId;
  int _followGeneration = 0;
  String? _followError;
  late HomeDataSource _source;
  late HomeCacheStore _cache;
  late CampusWeatherController _campusWeather;
  bool _ownsCampusWeather = false;

  HomeStatus? _status;
  List<HomeNotice>? _notices;
  HomeWeather? _weather;
  LoadPhase _statusPhase = LoadPhase.loading;
  LoadPhase _updatesPhase = LoadPhase.loading;
  LoadPhase _weatherPhase = LoadPhase.loading;
  int _tab = 0;
  int _epoch = 0;
  bool _refreshing = false;
  bool _weatherRetrying = false;
  bool _cloudReaction = false;
  String? _refreshFeedback;
  Timer? _feedbackTimer, _midnightTimer, _reactionTimer;
  Future<void>? _activeRefresh;
  Future<bool>? _activeNoticeRequest;
  late String _today = todayInManila(_viewNow);

  bool get _isPreview => kDebugMode && previewSchoolsEnabled && configuredDirectoryApiBaseUrl.trim().isEmpty && widget.dataSource == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _source = widget.dataSource ?? _makeSource();
    _cache = widget.cache ?? HomeCacheStore();
    _configureCampusWeather();
    _scheduleDateCheck();
    _loadFollows();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshAll(initial: true);
    });
  }

  void _configureCampusWeather() {
    final location = _locationKey(_viewProfile);
    _assignCampusWeather();
    _ownsCampusWeather = widget.weatherController == null;
    _campusWeather = widget.weatherController ?? CampusWeatherController(
      profile: _viewProfile,
      previewClock: _isPreview ? () => _viewNow : null,
      initialPreviewScenario: _weatherScene,
      previewRecovered: _recoveredWeather.contains(location),
      previewCampusCodes: Map.unmodifiable(_campusWeatherCodes),
      onPreviewRecovered: () => _recoveredWeather.add(location),
      // Only the explicit debug fixture session may display simulated weather.
      // Set --dart-define=RTG_WEATHER_PREVIEW=false to test live integration.
      previewMode: _isPreview && const bool.fromEnvironment('RTG_WEATHER_PREVIEW', defaultValue: true));
    _campusWeather.addListener(_syncCampusWeatherSummary);
  }

  void _syncCampusWeatherSummary() {
    if (!mounted || widget.dataSource != null) return;
    final controller = _campusWeather;
    final snap = controller.snapshot;
    final currentProfile = _viewProfile;
    final c = snap?.schoolId == currentProfile.schoolId && snap?.campusId == currentProfile.campusId
      ? snap?.current : null;
    final summary = c == null ? null : HomeWeather(
      condition: c.art, description: c.description,
      celsius: c.temperature, city: _viewProfile.city,
      provider: 'Open-Meteo', updatedAt: snap!.fetchedAt,
      cached: controller.stale || controller.failed);
    setState(() {
      _weather = summary;
      _weatherPhase = c == null ?
        controller.busy || controller.resolving ? LoadPhase.loading : LoadPhase.error :
        controller.stale || controller.failed ? LoadPhase.offline : LoadPhase.ready;
    });
  }

  HomeDataSource _makeSource() {
    final time = _previewTime;
    return _isPreview ? HomePreviewDataSource(_preview, clock: () => time,
        inputRecords: _previewRecords) : HomeHttpDataSource();
  }

  Future<void> _loadFollows() async {
    final generation = ++_followGeneration;
    try {
      final snapshot = await _followStore.loadOrMigrate(widget.profile);
      if (!mounted || generation != _followGeneration) return;
      final oldId = FollowedCampus.fromProfile(_viewProfile).id;
      final previousIds = _follows.map((f) => f.id).join('|');
      final newIds = snapshot.follows.map((f) => f.id).join('|');
      if (previousIds != newIds) _rankGeneration++;
      setState(() {
        _savedFollows = snapshot;
        _followError = null;
        if (_isPreview) {
          if (!_follows.any((f) => f.id == _previewActiveId)) {
            _previewActiveId = snapshot.activeId;
          }
          _resolvePreviewRank(selectFirst: _initialRank);
          _initialRank = false;
        }
      });
      if (_isPreview) {
        if (oldId != FollowedCampus.fromProfile(_viewProfile).id) {
          await _reloadView();
        }
        return;
      }
      final active = snapshot.activeFollow;
      if (active != null && active.id != FollowedCampus.fromProfile(widget.profile).id &&
          widget.onActiveProfile != null && !_switchingFollow) {
        await widget.onActiveProfile!(active.asProfile(widget.profile));
      }
      if (_initialRank && !_switchingFollow && !_refreshing && _statusPhase != LoadPhase.loading) {
        _initialRank = false;
        unawaited(_resolveLiveRank(selectFirst: true));
      }
    } catch (_) {
      if (mounted && generation == _followGeneration) {
        setState(() => _followError = 'Could not load followed schools.');
      }
    }
  }

  void _resolvePreviewRank({bool selectFirst = false}) {
    final source = _source;
    if (source is! HomePreviewDataSource) return;
    final previouslySuspended = _rankStatuses.entries.where((e) =>
      !e.value.cached && (e.value.state == ClassState.suspended || e.value.state == ClassState.partial)).map((e) => e.key).toSet();
    _rankStatuses = {for (final f in _follows)
      f.id: source.priorityStatus(previewDirectoryProfile(f.asProfile(widget.profile)))};
    final newSuspension = _rankStatuses.entries.any((e) => !previouslySuspended.contains(e.key) &&
      !e.value.cached && (e.value.state == ClassState.suspended || e.value.state == ClassState.partial));
    if ((selectFirst || newSuspension) && !_manualFollow && _gestureOrder == null && _rankedFollows.isNotEmpty) {
      _previewActiveId = _rankedFollows.first.id;
    }
  }

  // Bound live priority reads to one sequential pass. They use the same
  // authoritative source as the status card and never synthesize a result.
  int _rankGeneration = 0;
  Future<void> _resolveLiveRank({bool selectFirst = false}) async {
    if (_isPreview || _follows.length < 2) return;
    final generation = ++_rankGeneration;
    final source = _source;
    final follows = List<FollowedCampus>.of(_follows);
    final statuses = <String, HomeStatus>{};
    for (final f in follows) {
      if (!mounted || generation != _rankGeneration) return;
      final activeId = FollowedCampus.fromProfile(widget.profile).id;
      if (f.id == activeId) {
        if (_status != null) statuses[f.id] = _status!;
        continue;
      }
      try { statuses[f.id] = await source.status(f.asProfile(widget.profile)); } catch (_) {}
    }
    if (!mounted || generation != _rankGeneration) return;
    setState(() => _rankStatuses = statuses);
    if (selectFirst && !_manualFollow && !_switchingFollow && _gestureOrder == null && _rankedFollows.isNotEmpty &&
        _rankedFollows.first.id != FollowedCampus.fromProfile(_viewProfile).id) {
      await _selectFollow(_rankedFollows.first, manual: false);
    }
  }

  Future<void> _reloadView() async {
    if (!mounted) return;
    _epoch++;
    _activeRefresh = null; _activeNoticeRequest = null;
    setState(() {
      _status = null; _notices = null; _weather = null;
      _statusPhase = LoadPhase.loading; _updatesPhase = LoadPhase.loading;
      _weatherPhase = LoadPhase.loading; _refreshing = false; _weatherRetrying = false;
      _refreshFeedback = null;
      _replacePreviewWeather();
    });
    await _refreshAll(initial: true);
  }

  Future<void> _switchFollow(int delta) async {
    final ordered = _rankedFollows;
    final index = _followIndex + delta;
    if (_followIndex < 0 || index < 0 || index >= ordered.length) return;
    await _selectFollow(ordered[index]);
  }

  Future<void> _selectFollow(FollowedCampus target, {bool manual = true}) async {
    if (_switchingFollow || !_follows.any((f) => f.id == target.id)) return;
    if (previewSchoolsEnabled && PreviewSchoolCatalog.isKnownFixtureSchool(target.schoolId) &&
        !PreviewSchoolCatalog.isSelectable(target.schoolId, target.campusId, target.educationLevel)) {
      setState(() => _followError = 'This campus is no longer offered. Choose another in Settings.');
      return;
    }
    if (manual) _manualFollow = true;
    if (_isPreview) {
      // Preview selection is ephemeral, the real saved order/active ID stay intact.
      _previewActiveId = target.id;
      await _reloadView();
      return;
    }
    final current = _savedFollows;
    if (current == null || widget.onActiveProfile == null) return;
    setState(() { _switchingFollow = true; _followError = null; });
    final next = current.viewing(target.id);
    try {
      await _followStore.save(next);
      await widget.onActiveProfile!(target.asProfile(widget.profile));
      if (!mounted) return;
      setState(() { _savedFollows = next; _switchingFollow = false; });
    } catch (_) {
      try { await _followStore.save(current); } catch (_) {}
      if (mounted) setState(() {
        _savedFollows = current; _switchingFollow = false;
        _followError = 'Could not switch schools. Please try again.';
      });
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (FollowedCampus.fromProfile(oldWidget.profile).id != FollowedCampus.fromProfile(widget.profile).id) {
      if (_isPreview) {
        _previewActiveId = FollowedCampus.fromProfile(widget.profile).id;
        _manualFollow = true;
      } else {
        _rankGeneration++;
        _source = widget.dataSource ?? _makeSource();
      }
      // Clear old scoped results before another frame can be rendered.
      _epoch++;
      _activeRefresh = null; _activeNoticeRequest = null;
      _status = null; _notices = null; _weather = null;
      _statusPhase = LoadPhase.loading; _updatesPhase = LoadPhase.loading; _weatherPhase = LoadPhase.loading;
      _loadFollows();
      _reloadView();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncDate();
      _scheduleDateCheck();
      _campusWeather.ensureFresh();
    }
  }

  void _syncDate() {
    final newDate = todayInManila(_viewNow);
    if (newDate == _today || !mounted) return;
    // Yesterday's successful resolver result cannot silently become today's.
    // Retain the evidence as *cached*, make freshness explicit, and recheck.
    _epoch++;
    _activeRefresh = null;
    _activeNoticeRequest = null;
    setState(() {
      _today = newDate;
      _status = _status?.asCached();
      if (_status != null) _statusPhase = LoadPhase.offline;
      _notices = _notices?.map((n) => n.asCached()).toList();
      if (_notices != null) _updatesPhase = LoadPhase.offline;
      _weather = _weather?.asCached();
      if (_weather != null) _weatherPhase = LoadPhase.offline;
    });
    _refreshAll();
    _campusWeather.ensureFresh();
  }

  void _scheduleDateCheck() {
    _midnightTimer?.cancel();
    if (_isPreview) return;
    final now = inManila(DateTime.now());
    final next = DateTime.utc(now.year, now.month, now.day + 1);
    final delay = next.difference(now) + const Duration(seconds: 1);
    _midnightTimer = Timer(delay, () {
      _syncDate();
      if (mounted) _scheduleDateCheck();
    });
  }

  void _flashFeedback(String text, {bool successful = false}) {
    _feedbackTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _refreshFeedback = text;
      if (successful) _cloudReaction = true;
    });
    if (successful) {
      _reactionTimer?.cancel();
      _reactionTimer = Timer(const Duration(milliseconds: 620), () {
        if (mounted) setState(() => _cloudReaction = false);
      });
    }
    _feedbackTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _refreshFeedback = null);
    });
  }

  Future<void> _refreshAll({bool initial = false}) {
    if (_activeRefresh != null) return _activeRefresh!;
    final future = _performRefresh(initial);
    _activeRefresh = future;
    future.whenComplete(() {
      if (identical(_activeRefresh, future)) _activeRefresh = null;
    });
    return future;
  }

  Future<void> _performRefresh(bool initial) async {
    final epoch = ++_epoch;
    final source = _source;
    if (!initial && source is HomePreviewDataSource) source.retryProfile(_viewProfile);
    setState(() {
      _refreshing = true;
      _refreshFeedback = null;
      if (initial) {
        _statusPhase = LoadPhase.loading;
        _updatesPhase = LoadPhase.loading;
        _weatherPhase = LoadPhase.loading;
      }
    });
    final results = await Future.wait<bool>([
      _readStatus(source, epoch),
      _readNotices(source, epoch),
      _readWeather(source, epoch, force: !initial),
    ]);
    if (!mounted || epoch != _epoch) return;
    setState(() => _refreshing = false);
    _pull.value = 0;
    final success = results.every((ok) => ok);
    final partial = results.any((ok) => ok);
    if (!_isPreview && _savedFollows != null && (_initialRank || !initial)) {
      _initialRank = false;
      unawaited(_resolveLiveRank(selectFirst: !_manualFollow));
    }
    _flashFeedback(success ? 'Everything is up to date' : partial
      ? 'Some sections could not be updated' : 'Could not check for updates',
      successful: success);
  }

  Future<bool> _readStatus(HomeDataSource source, int epoch) async {
    try {
      final profile = _viewProfile;
      final value = await source.status(profile);
      if (!mounted || epoch != _epoch) return false;
      // A successful HTTP response can still carry an old check timestamp.
      // Never promote yesterday's resolver result to today's live status.
      final now = _viewNow;
      final checked = value.checkedAt;
      final today = inManila(now);
      final whenChecked = checked == null ? null : inManila(checked);
      final validCurrentDay = whenChecked != null &&
        today.year == whenChecked.year && today.month == whenChecked.month &&
        today.day == whenChecked.day &&
        !checked!.isAfter(now.add(const Duration(minutes: 5)));
      if (value.state == ClassState.unavailable) {
        if (_isPreview) debugPrint('preview.status.unresolved: ${value.basis ?? "policy"}');
        setState(() { _status = null; _statusPhase = LoadPhase.error;
          _rankStatuses.remove(FollowedCampus.fromProfile(profile).id); });
        return false;
      }
      final display = value.cached || !validCurrentDay ? value.asCached() : value;
      setState(() {
        _status = display;
        _rankStatuses[FollowedCampus.fromProfile(profile).id] = display;
        _statusPhase = display.cached ? LoadPhase.offline : LoadPhase.ready;
      });
      if (!_isPreview && !value.cached) {
        try { await _cache.storeStatus(_viewProfile, value); } catch (_) {}
      }
      return !display.cached;
    } catch (_) {
      if (!mounted || epoch != _epoch) return false;
      HomeStatus? preserved = _status;
      if (preserved == null && !_isPreview) preserved = await _cache.readStatus(_viewProfile);
      if (!mounted || epoch != _epoch) return false;
      setState(() {
        _status = preserved?.asCached();
        _rankStatuses.remove(FollowedCampus.fromProfile(_viewProfile).id);
        _statusPhase = preserved == null ? LoadPhase.error : LoadPhase.offline;
      });
      return false;
    }
  }

  Future<bool> _readNotices(HomeDataSource source, int epoch) {
    if (_activeNoticeRequest != null) return _activeNoticeRequest!;
    final future = _performReadNotices(source, epoch);
    _activeNoticeRequest = future;
    future.whenComplete(() {
      if (identical(_activeNoticeRequest, future)) _activeNoticeRequest = null;
    });
    return future;
  }

  /// Feed refreshes only the scoped announcement collection, never weather or
  /// the Home class-state resolver. It shares in-flight requests with Home.
  Future<bool> _refreshFeedNotices() async {
    if (_activeRefresh != null) {
      await _activeRefresh;
      return _updatesPhase == LoadPhase.ready;
    }
    return _readNotices(_source, _epoch);
  }

  Future<bool> _performReadNotices(HomeDataSource source, int epoch) async {
    try {
      final profile = _viewProfile;
      final values = (await source.notices(profile))
        .where((n) => n.appliesTo(profile)).toList();
      if (!mounted || epoch != _epoch) return false;
      setState(() {
        _notices = values;
        _updatesPhase = values.isEmpty ? LoadPhase.empty :
          values.any((n) => n.cached) ? LoadPhase.offline : LoadPhase.ready;
      });
      if (!_isPreview && !values.any((n) => n.cached)) {
        try { await _cache.storeNotices(_viewProfile, values); } catch (_) {}
      }
      return !values.any((n) => n.cached);
    } catch (_) {
      if (!mounted || epoch != _epoch) return false;
      List<HomeNotice>? preserved = _notices;
      if (preserved == null && !_isPreview) preserved = await _cache.readNotices(_viewProfile);
      if (!mounted || epoch != _epoch) return false;
      setState(() {
        _notices = preserved?.map((n) => n.asCached()).toList();
        _updatesPhase = preserved == null ? LoadPhase.error : LoadPhase.offline;
      });
      return false;
    }
  }

  Future<bool> _readWeather(HomeDataSource source, int epoch, {bool force = false}) async {
    if (widget.dataSource == null) {
      final controller = _campusWeather;
      final ok = force
        ? await controller.refresh(manual: true)
        : await controller.ensureFresh();
      if (!mounted || epoch != _epoch || !identical(controller, _campusWeather)) return false;
      _syncCampusWeatherSummary();
      return ok && _campusWeather.snapshot?.current != null;
    }
    try {
      final value = await source.weather(_viewProfile);
      if (!mounted || epoch != _epoch) return false;
      setState(() {
        _weather = value;
        _weatherPhase = value.cached ? LoadPhase.offline : LoadPhase.ready;
      });
      if (!_isPreview && !value.cached) {
        try { await _cache.storeWeather(_viewProfile, value); } catch (_) {}
      }
      return !value.cached;
    } catch (_) {
      if (!mounted || epoch != _epoch) return false;
      HomeWeather? preserved = _weather;
      if (preserved == null && !_isPreview) preserved = await _cache.readWeather(_viewProfile);
      if (!mounted || epoch != _epoch) return false;
      setState(() {
        _weather = preserved?.asCached();
        _weatherPhase = preserved == null ? LoadPhase.error : LoadPhase.offline;
      });
      return false;
    }
  }

  Future<void> _retryWeather() async {
    if (widget.dataSource == null) {
      if (!_campusWeather.busy) {
        final ok = await _campusWeather.refresh(manual: true);
        if (mounted) _flashFeedback(ok ? 'Weather refreshed' : 'Weather still unavailable');
      }
      return;
    }
    if (_weatherRetrying || _refreshing) return;
    _weatherRetrying = true;
    final epoch = ++_epoch;
    setState(() { _weatherPhase = LoadPhase.loading; });
    final succeeded = await _readWeather(_source, epoch);
    if (!mounted || epoch != _epoch) return;
    _weatherRetrying = false;
    _flashFeedback(succeeded ? 'Weather refreshed' : 'Weather still unavailable');
  }

  void _replacePreviewWeather() {
    _campusWeather.removeListener(_syncCampusWeatherSummary);
    if (_ownsCampusWeather) {
      _weatherScene = _campusWeather.previewScenario;
      _campusWeather.dispose();
    }
    _configureCampusWeather();
  }

  Future<void> _applyPreview({required AppPreset preset, required HomePreviewScenario scenario,
      required List<HomeNotice> records, required DateTime time, PreviewControls? controls,
          bool reset = false}) async {
    if (!_isPreview || !mounted) return;
    _appPreset = preset;
    _previewControls = reset ? PreviewControls() : controls ?? _previewControls;
    _preview = scenario;
    _previewRecords = List.unmodifiable(records);
    _previewTime = time;
    _manualFollow = false;
    _previewActiveId = _savedFollows?.activeId;
    _today = todayInManila(_viewNow);
    _source = _makeSource();
    if (!reset) _resolvePreviewRank(selectFirst: true);
    else _rankStatuses = {};
    if (reset && _campusWeather.isPreviewMode) {
      _recoveredWeather.clear();
      _campusWeatherCodes.clear();
      _weatherScene = WeatherPreviewScenario.sunnyDay;
      _campusWeather.setPreviewScenario(_weatherScene);
    }
    unawaited(_reloadView());
    if (!reset) _selectTab(0);
  }

  void _resetPreview() { unawaited(_applyPreview(preset: AppPreset.empty,
    scenario: HomePreviewScenario.ongoing, records: const [],
    time: defaultPreviewTime(HomePreviewScenario.ongoing), reset: true)); }

  void _showScenarioPicker() {
    if (!_isPreview) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CompactAppPreviewPage(
      profiles: [for (final f in _follows) previewDirectoryProfile(f.asProfile(widget.profile))],
      active: _appPreset, clock: _previewTime, controls: _previewControls,
          existingRecords: _previewRecords ?? const [],
      onApply: (preset, scenario, records, time, controls) => _applyPreview(preset: preset,
          scenario: scenario,
        records: records, time: time, controls: controls))));
  }

  void _replaceWeatherSelection(WeatherPreviewScenario scene) {
    if (!mounted) return;
    setState(() {
      _campusWeather.removeListener(_syncCampusWeatherSummary);
      if (_ownsCampusWeather) _campusWeather.dispose();
      _weatherScene = scene;
      _assignCampusWeather();
      _configureCampusWeather();
      _weather = null;
      _weatherPhase = LoadPhase.loading;
    });
    unawaited(_campusWeather.ensureFresh());
  }

  void _showWeatherScenarioPicker() {
    if (!_isPreview || !_campusWeather.isPreviewMode) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CompactWeatherPreviewPage(
      active: _weatherScene, onApply: (scene) {
        _recoveredWeather.clear();
        _weatherScene = scene;
        _replaceWeatherSelection(scene);
      })));
  }

  void _selectTab(int index) {
    if (_tab == index) return;
    setState(() => _tab = index);
    if (index == 2) _campusWeather.ensureFresh();
    if (index == 0) _loadFollows();
    if (_pages.hasClients) {
      if (readyReduceMotion(context)) {
        _pages.jumpToPage(index);
      } else {
        _pages.animateToPage(index, duration: const Duration(milliseconds: 310),
          curve: Curves.easeOutCubic);
      }
    }
  }

  void _openNotice(HomeNotice notice) {
    final openedSource = _source;
    final openedProfile = _viewProfile;
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: readyReduceMotion(context)
        ? Duration.zero : const Duration(milliseconds: 300),
      reverseTransitionDuration: readyReduceMotion(context)
        ? Duration.zero : const Duration(milliseconds: 270),
      pageBuilder: (context, animation, secondaryAnimation) => AnnouncementDetailsScreen(
        notice: notice,
        profile: openedProfile,
        // An optional genuine retry uses the existing authorized, scoped
        // announcements endpoint. The already-loaded full body opens instantly.
        loadNotice: () async {
          final current = await openedSource.notices(openedProfile);
          for (final candidate in current) {
            if (candidate.id == notice.id) return candidate;
          }
          return null;
        }),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(opacity: curved,
          child: SlideTransition(position: Tween<Offset>(
            begin: const Offset(.065, 0), end: Offset.zero).animate(curved), child: child));
      },
    ));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _followGeneration++;
    _rankGeneration++;
    _epoch++;
    _feedbackTimer?.cancel(); _midnightTimer?.cancel(); _reactionTimer?.cancel();
    _campusWeather.removeListener(_syncCampusWeatherSummary);
    if (_ownsCampusWeather) _campusWeather.dispose();
    _pages.dispose(); _homeScroll.dispose(); _pull.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, result) {
        if (!popped && _tab == 1 &&
            (_feedKey.currentState?.dismissFilter() ?? false)) return;
        if (!popped && _tab != 0) _selectTab(0);
      },
      child: Scaffold(
        backgroundColor: ReadyColors.canvas,
        body: SafeArea(bottom: false, child: PageView(
          controller: _pages,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _KeepPageAlive(child: TickerMode(enabled: _tab == 0, child: _homePage())),
            _KeepPageAlive(child: TickerMode(enabled: _tab == 1, child:
              FeedScreen(key: _feedKey, profile: _viewProfile, notices: _notices,
                clock: _isPreview ? () => _viewNow : null,
                referenceEffective: _isPreview ? (notice) => noticeCurrentlyEffective(notice,
                    _viewNow) &&
                  !previewSupersededByResumption(notice, _notices ?? const [],
                      _viewProfile, _viewNow) : null,
                phase: _updatesPhase, active: _tab == 1,
                onOpenNotice: _openNotice, onRefresh: _refreshFeedNotices))),
            _KeepPageAlive(child: TickerMode(enabled: _tab == 2, child: WeatherScreen(
              profile: _viewProfile, controller: _campusWeather, active: _tab == 2))),
            _KeepPageAlive(child: TickerMode(enabled: _tab == 3,
              child: SettingsScreen(profile: widget.profile, active: _tab == 3,
                store: widget.settingsStore, directory: widget.directory,
                onRestartPreview: _isPreview ? widget.onRestartPreview : null,
                onResetPreview: _isPreview ? _resetPreview : null,
                onShowPreviewScenarios: _isPreview ? _showScenarioPicker : null,
                onShowWeatherScenarios: _isPreview && _campusWeather.isPreviewMode ? _showWeatherScenarioPicker : null,
                previewViewingId: _isPreview ? FollowedCampus.fromProfile(_viewProfile).id : null,
                onPreviewView: _isPreview ? (target) async {
                  await _loadFollows();
                  await _selectFollow(target);
                } : null,
                onActiveProfile: (value) async {
                  if (FollowedCampus.fromProfile(value).id != FollowedCampus.fromProfile(widget.profile).id) {
                    _manualFollow = true;
                  }
                  if (widget.onActiveProfile != null) await widget.onActiveProfile!(value);
                },
                onNoFollows: widget.onNoFollows ?? () async {},
                authRepository: widget.authRepository,
                accountIdentity: widget.accountIdentity,
                onAuthenticated: widget.onAuthenticated,
                onSignOut: widget.onSignOut))),
          ],
        )),
        bottomNavigationBar: SafeArea(top: false,
          child: _BottomDock(selected: _tab, onSelected: _selectTab)),

      ),
    );
  }

  Widget _homePage() {
    final notices = _notices ?? const <HomeNotice>[];
    final currentEmergency = activeEmergency(notices, _viewProfile, _viewNow);
    final newest = relevantRecentNotices(notices, _viewProfile);
    final linked = _status?.announcementId == null ? null :
      notices.where((n) => n.id == _status!.announcementId &&
        n.appliesTo(_viewProfile) &&
        noticeSupportsClassStatusLink(n)).firstOrNull;
    return RefreshIndicator(
      color: ReadyColors.deepBlue,
      backgroundColor: ReadyColors.surface,
      displacement: 68,
      strokeWidth: 2.5,
      triggerMode: RefreshIndicatorTriggerMode.onEdge,
      onRefresh: () => _refreshAll(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification && notification.dragDetails != null) {
            final stretch = -math.min(0.0, notification.metrics.pixels);
            _pull.value = (stretch / 115).clamp(0.0, 1.0);
          } else if (notification is OverscrollNotification &&
              notification.overscroll < 0 && notification.dragDetails != null) {
            _pull.value = (_pull.value + (-notification.overscroll / 220)).clamp(0.0, 1.0);
          } else if (notification is ScrollEndNotification) {
            _pull.value = 0;
          }
          return false;
        },
        child: ScrollConfiguration(
          behavior: const MaterialScrollBehavior().copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse,
              PointerDeviceKind.stylus}),
          child: ListView(controller: _homeScroll,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 34),
            children: [
              Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 21),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _homeHeader(),
                    if (currentEmergency != null) ...[
                      const SizedBox(height: 18),
                      EmergencyCard(notice: currentEmergency,
                        cached: _updatesPhase == LoadPhase.offline,
                        onOpen: () => _openNotice(currentEmergency)),
                    ],
                    const SizedBox(height: 17),
                    Semantics(
                      container: true,
                      label: _followCount > 1
                        ? 'Class status for ${_viewProfile.schoolName}, '
                          '${_viewProfile.campusName}. Swipe to switch followed school.'
                        : 'Class status for ${_viewProfile.schoolName}',
                      customSemanticsActions: _followCount > 1
                        ? {
                            CustomSemanticsAction(label: 'Next followed school'):
                              () { _switchFollow(1); },
                            CustomSemanticsAction(label: 'Previous followed school'):
                              () { _switchFollow(-1); },
                          } : <CustomSemanticsAction, VoidCallback>{},
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: _followCount > 1
                          ? (_) { _heroSwipeDistance = 0;
                            _gestureOrder = List.of(_rankedFollows);
                            _gestureId = FollowedCampus.fromProfile(_viewProfile).id;
                          } : null,
                        onHorizontalDragUpdate: _followCount > 1
                          ? (details) => _heroSwipeDistance += (details.primaryDelta ?? 0)
                          : null,
                        onHorizontalDragCancel: _followCount > 1 ? () {
                          setState(() { _gestureOrder = null; _gestureId = null; _heroSwipeDistance = 0; });
                        } : null,
                        onHorizontalDragEnd: _followCount > 1
                          ? (details) {
                              final velocity = details.primaryVelocity ?? 0;
                              final direction = _heroSwipeDistance.abs() >= 55
                                ? _heroSwipeDistance : velocity;
                              if (_heroSwipeDistance.abs() >= 55 ||
                                  velocity.abs() >= 140) {
                                final order = _gestureOrder ?? _rankedFollows;
                                final start = order.indexWhere((f) => f.id == _gestureId);
                                final target = start + (direction < 0 ? 1 : -1);
                                if (start >= 0 && target >= 0 && target < order.length &&
                                    _gestureId == FollowedCampus.fromProfile(_viewProfile).id) {
                                  _selectFollow(order[target]);
                                }
                              }
                              if (mounted) setState(() {
                                _heroSwipeDistance = 0; _gestureOrder = null; _gestureId = null;
                              });
                            } : null,
                        child: StatusHero(status: _status, phase: _statusPhase,
                          refreshing: _refreshing, onRefresh: () => _refreshAll(),
                          hasDetails: linked != null,
                          onPrimary: () => linked != null ? _openNotice(linked) : _selectTab(1),
                          errorMessage: _statusPhase == LoadPhase.error
                            ? (_isPreview ? 'Could not resolve test status' : 'Could not reach the official status service') : null),
                      ),
                    ),
                    if (_followCount > 1)
                      Align(alignment: Alignment.centerRight, child: Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Text(
                          '${_followIndex + 1} '
                          'of $_followCount',
                          style: readyBody(11.7, color: ReadyColors.secondary,
                            weight: FontWeight.w700)))),
                    if (_followError != null) Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(_followError!, style: readyBody(12,
                        color: const Color(0xFF86212A)))),
                    if (_refreshFeedback != null) ...[
                      const SizedBox(height: 8),
                      Semantics(liveRegion: true, child: Text(_refreshFeedback!,
                        style: readyBody(12.5, color: ReadyColors.secondary))),
                    ],
                    const SizedBox(height: 23),
                    LatestUpdatesSection(notices: newest, phase: _updatesPhase,
                      onAll: () => _selectTab(1), onOpen: _openNotice,
                      onRetry: () => _refreshAll()),
                    const SizedBox(height: 22),
                    WeatherCard(weather: _weather, phase: _weatherPhase,
                      location: _viewProfile.city, onForecast: () => _selectTab(2),
                      onRetry: _retryWeather),
                    const SizedBox(height: 26),
                  ])))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _homeHeader() {
    final level = switch (_viewProfile.educationLevel) {
      'college' => 'College',
      'shs' => 'Senior High School',
      'jhs' => 'Junior High School',
      'preschool' => 'Pre-school',
      'elementary' => 'Elementary',
      'graduate' => 'Graduate',
      _ => _viewProfile.educationLevel,
    };
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Today', style: readyBody(13.5,
          color: ReadyColors.secondary, weight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(_today, style: readyHeading(27)),
        const SizedBox(height: 8),
        Text('${_viewProfile.schoolName}\n${_viewProfile.campusName}, $level',
          style: readyBody(12.7, color: ReadyColors.secondary,
            weight: FontWeight.w700)),
      ])),
      const SizedBox(width: 8),
      ValueListenableBuilder<double>(valueListenable: _pull,
        builder: (context, strength, _) {
          final reduce = readyReduceMotion(context);
          return Transform.translate(
            offset: Offset(0, reduce ? 0 : 11 * strength),
            child: Transform.scale(scale: reduce ? 1 : 1 + .065 * strength,
              child: SizedBox(
                key: widget.landingCloudKey,
                width: 84, height: 84 * (140 / 160),
                child: Opacity(opacity: widget.handoffLanding ? 0 : 1,
                  child: SoftCloud(width: 84, celebrate: _cloudReaction,
                    pauseMotion: widget.handoffLanding)),
              )));
        }),
    ]);
  }

  Widget _destinationPage(String name) {
    return ListView(padding: const EdgeInsets.fromLTRB(22, 25, 22, 32), children: [
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(name, style: readyHeading(29)),
          const SizedBox(height: 7),
          Text(_viewProfile.campusName, style: readyBody(13.5,
            color: ReadyColors.secondary)),
          const SizedBox(height: 22),
          if (name != 'Weather') ...[
            Text('My school', style: readyHeading(20)),
            const SizedBox(height: 12),
            _settingsRow('School', _viewProfile.schoolName),
            _settingsRow('Campus', _viewProfile.campusName),
            _settingsRow('Education level', _viewProfile.educationLevel),
            _settingsRow('Notification preference',
              _viewProfile.notificationsRequested ? 'Requested' : 'Off'),
            if (!_campusWeather.isPreviewMode)
              _settingsRow('Weather source', 'Open-Meteo (CC BY 4.0)'),
            const SizedBox(height: 12),
            if (widget.onRestartPreview != null) ...[
              const SizedBox(height: 18),
              ReadyTapSurface(onTap: widget.onRestartPreview,
                background: ReadyColors.selected, radius: 16,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.replay_rounded, color: ReadyColors.deepBlue),
                  const SizedBox(width: 8),
                  Text('Review onboarding again', style: readyBody(14,
                    color: ReadyColors.deepBlue, weight: FontWeight.w800)),
                ])),
            ],
          ],
          const SizedBox(height: 18),
        ]))),
    ]);
  }

  Widget _settingsRow(String label, String value) => Container(
    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: ReadyColors.edge))),
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: readyBody(12.5, color: ReadyColors.secondary)),
      const SizedBox(height: 3),
      Text(value, style: readyBody(14, weight: FontWeight.w800)),
    ]));
}

class _BottomDock extends StatelessWidget {
  const _BottomDock({required this.selected, required this.onSelected});
  final int selected;
  final ValueChanged<int> onSelected;
  static const _labels = ['Home', 'Feed', 'Weather', 'Settings'];
  static const _icons = [Icons.home_rounded, Icons.article_outlined,
    Icons.cloud_outlined, Icons.settings_outlined];
  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(color: ReadyColors.surface,
      border: Border(top: BorderSide(color: ReadyColors.edge, width: 1))),
    padding: const EdgeInsets.fromLTRB(8, 5, 8, 3),
    child: Row(children: [
      for (var i = 0; i < _labels.length; i++) Expanded(child:
        Semantics(selected: selected == i,
          child: _NavItem(icon: _icons[i], label: _labels[i],
            selected: selected == i, onTap: () => onSelected(i)))),
    ]));
}

class _NavItem extends StatefulWidget {
  const _NavItem({required this.icon, required this.label,
    required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    return AnimatedScale(scale: pressed && !reduced ? .953 : 1,
      duration: Duration(milliseconds: pressed ? 115 : 180),
      curve: Curves.easeOutCubic,
      child: Material(color: Colors.transparent,
        child: InkWell(onTap: widget.onTap,
          borderRadius: BorderRadius.circular(15),
          onHighlightChanged: (v) {if (mounted) setState(() => pressed = v);},
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(duration: reduced ? Duration.zero : const Duration(milliseconds: 230),
                curve: Curves.easeOutCubic,
                width: 59, height: 33,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: widget.selected ? ReadyColors.selected : Colors.transparent,
                  borderRadius: BorderRadius.circular(13)),
                child: AnimatedSlide(offset: widget.selected && !reduced
                  ? const Offset(0, -.085) : Offset.zero,
                  duration: const Duration(milliseconds: 220),
                  child: Icon(widget.icon, size: 23,
                    color: widget.selected ? ReadyColors.deepBlue : ReadyColors.secondary))),
              const SizedBox(height: 3),
              Text(widget.label, style: readyBody(11.8,
                color: widget.selected ? ReadyColors.deepBlue : ReadyColors.secondary,
                weight: widget.selected ? FontWeight.w900 : FontWeight.w700)),
            ])),
        ),
      ),
    );
  }
}

/// Compatibility for existing widget tests and older code. New routes use
/// AnnouncementDetailsScreen directly; there is only one real detail UI.
class AnnouncementDetailBridge extends StatelessWidget {
  const AnnouncementDetailBridge({super.key, required this.notice});
  final HomeNotice notice;
  @override
  Widget build(BuildContext context) => AnnouncementDetailsScreen(notice: notice);
}

/// Keeps tab element trees, controller positions and illustration phases alive
/// when the PageView moves between its independently designed destinations.
class _KeepPageAlive extends StatefulWidget {
  const _KeepPageAlive({required this.child});
  final Widget child;
  @override
  State<_KeepPageAlive> createState() => _KeepPageAliveState();
}
class _KeepPageAliveState extends State<_KeepPageAlive>
    with AutomaticKeepAliveClientMixin<_KeepPageAlive> {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
