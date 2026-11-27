import 'dart:async';
import 'package:flutter/material.dart';
import '../../domain/home_models.dart';
import '../../domain/setup_selection.dart';
import '../../theme/ready_theme.dart';
import '../../theme/announcement_semantics.dart';
import '../../widgets/living_illustrations.dart' show readyReduceMotion;
import '../../widgets/soft_cloud.dart';
import '../home/home_ui_parts.dart';
import 'feed_filter_morph.dart';
import 'feed_query.dart';
import 'feed_effective_selection.dart';
import 'feed_state_art.dart';
import 'feed_notice_components.dart';
import 'living_announcement_paper.dart';
import 'older_announcements_screen.dart';

/// A focused current-information Feed backed by the existing full authorized
/// collection. Only the latest four are visible until the user searches or
/// deliberately opens the separate, locally paged history screen.
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, required this.profile, required this.notices,
    required this.phase, required this.onOpenNotice, required this.onRefresh,
    this.active = true, this.clock, this.referenceEffective});
  final StudentProfile profile;
  final List<HomeNotice>? notices;
  final LoadPhase phase;
  final ValueChanged<HomeNotice> onOpenNotice;
  final Future<bool> Function() onRefresh;
  final bool active;
  final DateTime Function()? clock;
  final bool Function(HomeNotice)? referenceEffective;

  @override
  State<FeedScreen> createState() => FeedScreenState();
}

class FeedScreenState extends State<FeedScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _filterKey = GlobalKey<FeedFilterMorphState>();
  Timer? _pollTimer;
  Timer? _effectiveTimer;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  bool dismissFilter() => _filterKey.currentState?.dismissPanel() ?? false;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _pull = ValueNotifier<double>(0);
  FeedCategory _category = FeedCategory.all;
  List<HomeNotice> _matches = const [];
  int _visibleCount = 12;
  bool _filterOpen = false;
  bool _scrollOnModalClose = false;
  bool _checking = false;
  Set<String> _pendingIds = {};
  DateTime? _lastCheck;
  static const _batchSize = 12;
  static const _minCheckInterval = Duration(seconds: 40);
  late final ValueNotifier<List<HomeNotice>> _historySource;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _historySource = ValueNotifier<List<HomeNotice>>(
      widget.notices ?? const <HomeNotice>[]);
    _pollTimer = Timer.periodic(const Duration(seconds: 90), (_) {
      if (mounted && widget.active) _checkForUpdates();
    });
    _search.addListener(_onQueryChanged);
    _scroll.addListener(_onScroll);
    _rebuildMatches();
    _scheduleEffectivity();
    if (widget.active) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkForUpdates();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.active) {
      setState(() => _rebuildMatches());
      _scheduleEffectivity();
      _checkForUpdates();
    }
  }

  @override
  void didUpdateWidget(covariant FeedScreen old) {
    super.didUpdateWidget(old);
    final profileChanged = old.profile.schoolId != widget.profile.schoolId ||
      old.profile.campusId != widget.profile.campusId ||
      old.profile.educationLevel != widget.profile.educationLevel;
    if (profileChanged) {
      _pendingIds.clear();
      _visibleCount = _batchSize;
      _lastCheck = null;
      _category = FeedCategory.all;
      // didUpdateWidget executes during a parent build: avoid a synchronous
      // TextEditingController notification that would call setState in build.
      _search.removeListener(_onQueryChanged);
      _search.clear();
      _search.addListener(_onQueryChanged);
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    if (!identical(old.notices, widget.notices) || profileChanged ||
        old.phase != widget.phase) {
      // Keep the nested history route synchronized without setState during
      // the parent's build; authoritative retractions apply there too.
      final latest = widget.notices ?? const <HomeNotice>[];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _historySource.value = latest;
      });
      final previousIds = old.notices?.map((n) => n.id).toSet() ?? <String>{};
      final incoming = (widget.notices ?? const <HomeNotice>[])
        .where((n) => n.appliesTo(widget.profile) &&
          feedMatchesNotice(n, FeedQuery(search: _search.text, category: _category)))
        .map((n) => n.id).toSet();
      final added = incoming.difference(previousIds);
      final away = _scroll.hasClients && _scroll.offset > 190;
      if (away && !profileChanged && previousIds.isNotEmpty &&
          widget.phase != LoadPhase.error) {
        _pendingIds.addAll(added);
      }
      // Retracted/removed notices never stay visible through staging.
      _pendingIds.removeWhere((id) => !incoming.contains(id));
      _rebuildMatches();
      _scheduleEffectivity();
    }
    if (widget.active && !old.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkForUpdates();
      });
    }
  }

  void _rebuildMatches() {
    _matches = filterFeedArchive(widget.notices ?? const <HomeNotice>[],
      widget.profile, FeedQuery(search: _search.text, category: _category));
    if (_visibleCount > _matches.length + _batchSize) {
      _visibleCount = (_matches.length + _batchSize)
          .clamp(_batchSize, 1 << 30).toInt();
    }
  }

  void _scheduleEffectivity() {
    _effectiveTimer?.cancel();
    if (widget.clock != null) return;
    final next = nextFeedBoundary(_matches, _now);
    if (next == null) return;
    _effectiveTimer = Timer(next.difference(_now) +
      const Duration(milliseconds: 50), () {
      if (!mounted) return;
      setState(() => _rebuildMatches());
      _scheduleEffectivity();
    });
  }

  void _onQueryChanged() {
    if (!mounted) return;
    setState(() {
      _visibleCount = _batchSize;
      _pendingIds.clear();
      _rebuildMatches();
    });
    _scheduleEffectivity();
    _scrollToTop();
  }

  void _onCategoryChanged(FeedCategory value) {
    setState(() {
      _category = value;
      _visibleCount = _batchSize;
      _pendingIds.clear();
      _rebuildMatches();
    });
    _scheduleEffectivity();
    if (_filterOpen) _scrollOnModalClose = true;
    else _scrollToTop();
  }

  void _scrollToTop() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    final reduce = readyReduceMotion(context);
    if (reduce) { _scroll.jumpTo(0); return; }
    _scroll.animateTo(0, duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (_pendingIds.isNotEmpty && position.pixels <= 6 && !_checking) {
      setState(() => _pendingIds.clear());
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (_filterOpen || !widget.active) return false;
    if (notification is OverscrollNotification &&
        notification.overscroll < 0 && notification.metrics.pixels <= 1 &&
        !_checking) {
      _pull.value = (_pull.value - notification.overscroll).clamp(0.0, 108.0).toDouble();
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null && notification.metrics.pixels <= 0 &&
        (notification.scrollDelta ?? 0) < 0 && !_checking) {
      _pull.value = (_pull.value - notification.scrollDelta!).clamp(0.0, 108.0).toDouble();
    } else if (notification is ScrollEndNotification) {
      if (_pull.value >= 72) _checkForUpdates(force: true);
      else if (!_checking) _pull.value = 0;
    }
    return false;
  }

  Future<void> _checkForUpdates({bool force = false}) async {
    if (!mounted || _checking) return;
    final now = DateTime.now();
    if (!force && _lastCheck != null &&
        now.difference(_lastCheck!) < _minCheckInterval) return;
    _lastCheck = now;
    setState(() => _checking = true);
    try {
      await widget.onRefresh();
    } catch (_) {
      // Home's source handler handles unavailable/cached presentation.
    } finally {
      if (mounted) {
        setState(() => _checking = false);
        _pull.value = 0;
      }
    }
  }

  Future<void> _revealNew() async {
    if (_pendingIds.isEmpty) return;
    _searchFocus.unfocus();
    if (_scroll.hasClients && _scroll.offset > 0) {
      if (readyReduceMotion(context)) _scroll.jumpTo(0);
      else await _scroll.animateTo(0,
        duration: const Duration(milliseconds: 470), curve: Curves.easeInOutCubic);
    }
    if (mounted) setState(() => _pendingIds.clear());
  }

  Future<void> _openOlderAnnouncements() async {
    if (_filterOpen) return;
    _searchFocus.unfocus();
    final selectedCategory = _category;
    final current = selectEffectiveFeed(_matches, _now, isEffective: widget.referenceEffective);
    final reserved = <String>{
      if (current.featured != null) current.featured!.id,
      ...current.others.take(3).map((n) => n.id),
    };
    await Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: readyReduceMotion(context)
        ? Duration.zero : const Duration(milliseconds: 300),
      reverseTransitionDuration: readyReduceMotion(context)
        ? Duration.zero : const Duration(milliseconds: 270),
      pageBuilder: (routeContext, animation, secondaryAnimation) =>
        OlderAnnouncementsScreen(
          source: _historySource, reservedIds: reserved,
          profile: widget.profile,
          category: selectedCategory, clock: widget.clock,
          cached: widget.phase == LoadPhase.offline ||
            (widget.notices?.any((n) => n.cached) ?? false),
          onOpenNotice: widget.onOpenNotice,
        ),
      transitionsBuilder: (routeContext, animation, secondary, child) {
        final curved = CurvedAnimation(parent: animation,
          curve: Curves.easeOutCubic);
        return FadeTransition(opacity: curved,
          child: SlideTransition(position: Tween<Offset>(
            begin: const Offset(.065, 0), end: Offset.zero)
              .animate(curved), child: child));
      },
    ));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _effectiveTimer?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _search.removeListener(_onQueryChanged);
    _search.dispose();
    _searchFocus.dispose();
    _pull.dispose();
    _historySource.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Stage genuine arrivals above the current reading position until requested.
    final stagedDisplay = _matches.where((n) => !_pendingIds.contains(n.id))
      .toList(growable: false);
    // If retractions removed every old item, don't index into an empty list
    // while newly arrived records are staged.
    final display = stagedDisplay.isEmpty ? _matches : stagedDisplay;
    final selection = selectEffectiveFeed(display, _now, isEffective: widget.referenceEffective);
    final featured = selection.featured;
    final recent = selection.others;
    final searching = _search.text.trim().isNotEmpty;
    final searchSlice = searching
      ? sliceFeedArchive(display, limit: _visibleCount) : null;
    final isLoading = widget.notices == null && widget.phase == LoadPhase.loading;
    final hasCache = widget.phase == LoadPhase.offline ||
      (widget.notices?.any((n) => n.cached) ?? false);
    final noConnection = widget.notices == null &&
      (widget.phase == LoadPhase.error || widget.phase == LoadPhase.offline);
    final noAll = _matches.isEmpty && _search.text.trim().isEmpty &&
      _category == FeedCategory.all;
    final filterNoMatch = _matches.isEmpty && !noAll;
    final showPill = _pendingIds.isNotEmpty && !_filterOpen &&
      _scroll.hasClients && _scroll.offset > 190;
    return Stack(children: [
      NotificationListener<ScrollNotification>(onNotification: _onScrollNotification,
        child: CustomScrollView(
          key: const PageStorageKey<String>('ready-feed-scroll'),
          controller: _scroll,
          physics: _filterOpen ? const NeverScrollableScrollPhysics() :
            const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(child: Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Padding(padding: const EdgeInsets.fromLTRB(23, 26, 23, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Feed', style: readyHeading(30)),
                    const SizedBox(height: 5),
                    Row(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.location_on_outlined, size: 16,
                            color: ReadyColors.secondary)),
                        const SizedBox(width: 5),
                        Expanded(child: Text(_campusContext(widget.profile),
                          style: readyBody(12.7, color: ReadyColors.secondary,
                            weight: FontWeight.w700))),
                      ]),
                    const SizedBox(height: 19),
                    TextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      textInputAction: TextInputAction.search,
                      style: readyBody(15),
                      decoration: InputDecoration(
                        hintText: 'Search announcements',
                        prefixIcon: const Icon(Icons.search_rounded, size: 21),
                        suffixIcon: _search.text.isEmpty ? null : IconButton(
                          tooltip: 'Clear search',
                          onPressed: _search.clear,
                          icon: const Icon(Icons.close_rounded, size: 19)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FeedFilterMorph(key: _filterKey, selected: _category,
                      onSelected: _onCategoryChanged,
                      onModalChanged: (open) {
                        if (!mounted) return;
                        setState(() => _filterOpen = open);
                        if (!open && _scrollOnModalClose) {
                          _scrollOnModalClose = false;
                          _scrollToTop();
                        }
                      }),
                    if (hasCache && widget.notices != null) ...[
                      const SizedBox(height: 14),
                      Row(children: [
                        const Icon(Icons.cloud_off_outlined,
                          size: 16, color: ReadyColors.secondary),
                        const SizedBox(width: 7),
                        Text('Last known information', style: readyBody(12.5,
                          color: ReadyColors.secondary, weight: FontWeight.w800)),
                      ]),
                    ],
                    const SizedBox(height: 22),
                  ]))),
            )),
            if (isLoading)
              SliverToBoxAdapter(child: _centered(
                _FeedSkeletonBreathing(child: _loadingSkeletons())))
            else if (noConnection)
              SliverToBoxAdapter(child: _centered(_feedbackState(
                art: FeedArtKind.unavailable,
                title: 'Announcements unavailable',
                description: 'We couldn’t load announcements right now.',
                allowRetry: true)))
            else if (noAll || filterNoMatch)
              SliverToBoxAdapter(child: _centered(_feedbackState(
                art: filterNoMatch ? FeedArtKind.search : FeedArtKind.empty,
                title: filterNoMatch
                  ? hasCache ? 'No matching saved announcements' : 'No matching announcements'
                  : hasCache ? 'No saved announcements' : 'No announcements yet',
                description: null, allowRetry: false)))
            else if (searching) ...[
              SliverToBoxAdapter(child: _centered(Padding(
                padding: const EdgeInsets.fromLTRB(23, 0, 23, 12),
                child: Text('Search results', style: readyHeading(19))))),
              SliverPadding(padding: const EdgeInsets.only(bottom: 8),
                sliver: SliverList.builder(
                  itemCount: searchSlice!.items.length,
                  itemBuilder: (context, index) {
                    final notice = searchSlice!.items[index];
                    return _centered(Padding(
                      key: ValueKey<String>('feed-search-${notice.id}'),
                      padding: const EdgeInsets.fromLTRB(23, 0, 23, 9),
                      child: FeedCompactNoticeRow(notice: notice, now: _now,
                        onTap: () => widget.onOpenNotice(notice))));
                  },
                )),
              if (searchSlice!.nextCursor != null)
                SliverToBoxAdapter(child: _centered(Padding(
                  padding: const EdgeInsets.fromLTRB(23, 6, 23, 20),
                  child: _loadMoreSearchResults()))),
            ] else SliverToBoxAdapter(child: _centered(Padding(
              padding: const EdgeInsets.fromLTRB(23, 0, 23, 26),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Latest announcement', style: readyHeading(19)),
                  const SizedBox(height: 12),
                  if (featured != null)
                    FeedNoticeCard(
                      key: ValueKey<String>('feed-featured-${featured.id}'),
                      notice: featured, active: widget.active,
                      onTap: () => widget.onOpenNotice(featured))
                  else Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(color: ReadyColors.surface,
                      border: Border.all(color: ReadyColors.edge),
                      borderRadius: BorderRadius.circular(19)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No active announcements right now',
                          style: readyHeading(18)),
                        const SizedBox(height: 7),
                        Text('You can still check previous announcements below.',
                          style: readyBody(13.5, color: ReadyColors.secondary)),
                      ])),
                  if (recent.isNotEmpty) ...[
                    const SizedBox(height: 25),
                    Text('Recent announcements', style: readyHeading(19)),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(color: ReadyColors.surface,
                        border: Border.all(color: ReadyColors.edge),
                        borderRadius: BorderRadius.circular(19)),
                      child: Column(children: [
                        for (var i = 0; i < recent.length && i < 3; i++) ...[
                          if (i > 0) const Divider(height: 1, thickness: 1,
                            indent: 15, endIndent: 15, color: ReadyColors.edge),
                          FeedCompactNoticeRow(
                            key: ValueKey<String>('feed-recent-${recent[i].id}'),
                            notice: recent[i], withBorder: false, now: _now,
                            onTap: () => widget.onOpenNotice(recent[i])),
                        ],
                      ])),
                  ],
                  if (recent.length > 3) ...[
                    const SizedBox(height: 8),
                    _browseOlderAction(),
                  ],
                ],
              )))),
            // Local batches are available synchronously. Never display a
            // fake network-loading indicator for mere presentation paging.
            const SliverToBoxAdapter(child: SizedBox(height: 26)),
          ],
        )),
      Positioned(top: 2, left: 0, right: 0, child: IgnorePointer(
        child: ValueListenableBuilder<double>(valueListenable: _pull,
          builder: (context, amount, _) => AnimatedOpacity(
            opacity: amount > 6 || _checking && _pull.value > 0 ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Transform.translate(
              offset: Offset(0, (amount / 4 - 17).clamp(-17.0, 9.0).toDouble()),
              child: Center(child: Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(color: ReadyColors.canvas,
                  shape: BoxShape.circle),
                child: amount > 2 || _checking
                  ? SoftCloud(width: 45, celebrate: _checking)
                  : const SizedBox(width: 45, height: 39),
              )))))),
      ),
      Positioned(top: 12, left: 0, right: 0,
        child: AnimatedSwitcher(
          duration: readyReduceMotion(context)
            ? Duration.zero : const Duration(milliseconds: 230),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(position: Tween<Offset>(
              begin: const Offset(0, -.14), end: Offset.zero).animate(animation),
              child: child)),
          child: !showPill ? const SizedBox.shrink(key: ValueKey('no-new')) :
            Center(key: const ValueKey('new-pill'), child: Semantics(liveRegion: true,
          child: ReadyTapSurface(
            onTap: _revealNew,
            background: ReadyColors.selected, radius: 100,
            borderColor: const Color(0xFFC8D9FF),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            semanticLabel: '${_pendingIds.length} new announcements, show newest',
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.arrow_upward_rounded, size: 17,
                color: ReadyColors.deepBlue),
              const SizedBox(width: 7),
              Text(_pendingIds.length == 1 ? '1 new announcement' :
                '${_pendingIds.length} new announcements',
                style: readyBody(13.5, color: ReadyColors.deepBlue,
                  weight: FontWeight.w900)),
            ]))),
        )),
      ),
    ]);
  }

  /// Show only saved student context, never a guessed or GPS location.
  String _campusContext(StudentProfile profile) {
    final campus = profile.campusName.trim();
    final city = profile.city.trim();
    if (city.isEmpty || city.toLowerCase() == campus.toLowerCase()) {
      return campus;
    }
    return '$campus, $city';
  }

  Widget _browseOlderAction() => ReadyTapSurface(
    onTap: _openOlderAnnouncements,
    background: ReadyColors.canvas,
    radius: 14,
    shrink: .99,
    padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 8),
    semanticLabel: 'Browse older announcements',
    child: Row(mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text('Browse older announcements',
          textAlign: TextAlign.center,
          style: readyBody(13.5, color: ReadyColors.deepBlue,
            weight: FontWeight.w900))),
        const SizedBox(width: 8),
        const Icon(Icons.arrow_forward_rounded, size: 18,
          color: ReadyColors.deepBlue),
      ]));

  Widget _loadMoreSearchResults() => ReadyTapSurface(
    onTap: () => setState(() => _visibleCount =
      (_visibleCount + _batchSize).clamp(0, _matches.length).toInt()),
    background: ReadyColors.selected,
    radius: 15,
    semanticLabel: 'Load more search results',
    child: Center(child: Text('Load more results',
      style: readyBody(14, color: ReadyColors.deepBlue,
        weight: FontWeight.w900))));

  Widget _centered(Widget child) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 580), child: child));

  Widget _loadingSkeletons() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 23),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (var i = 0; i < 3; i++)
      Padding(padding: const EdgeInsets.only(bottom: 13),
        child: Container(height: 128,
          decoration: BoxDecoration(color: ReadyColors.surface,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: ReadyColors.edge)),
          child: Padding(padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_skeleton(112, 10), _skeleton(46, 10)]),
                const SizedBox(height: 15),
                _skeleton(double.infinity, 13),
                const SizedBox(height: 10),
                _skeleton(160, 13),
                const SizedBox(height: 14),
                _skeleton(82, 14),
              ])),
        )),
    ]));

  Widget _skeleton(double width, double height) => Container(
    width: width, height: height,
    decoration: BoxDecoration(color: const Color(0xFFE9EDF4),
      borderRadius: BorderRadius.circular(6)));

  Widget _feedbackState({required FeedArtKind art, required String title,
    required String? description, required bool allowRetry}) =>
    Padding(padding: const EdgeInsets.fromLTRB(25, 14, 25, 30),
      child: Column(children: [
        FeedStateArt(kind: art),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: readyHeading(22)),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(description, textAlign: TextAlign.center,
            style: readyBody(14, color: ReadyColors.secondary)),
        ],
        if (allowRetry) ...[
          const SizedBox(height: 20),
          ReadyTapSurface(onTap: _checking ? null : () => _checkForUpdates(force: true),
            radius: 16, background: ReadyColors.selected,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.refresh_rounded, color: ReadyColors.deepBlue),
              const SizedBox(width: 7),
              Text(_checking ? 'Checking…' : 'Retry', style: readyBody(14,
                weight: FontWeight.w900, color: ReadyColors.deepBlue)),
            ])),
        ],
      ]));
}

/// A complete editorial latest-notice composition. The artwork is the only
/// continuously moving element: issuer, headline and excerpt stay still.
class FeedNoticeCard extends StatefulWidget {
  const FeedNoticeCard({super.key, required this.notice, required this.onTap,
    this.active = true});

  final HomeNotice notice;
  final VoidCallback onTap;
  final bool active;

  @override
  State<FeedNoticeCard> createState() => _FeedNoticeCardState();
}

class _FeedNoticeCardState extends State<FeedNoticeCard> {
  final _paperKey = GlobalKey<LivingAnnouncementPaperState>();
  Timer? _tapUnlock;
  bool _navigating = false;

  void _open() {
    if (_navigating) return;
    _navigating = true;
    _paperKey.currentState?.beginOpening();
    // Navigation is immediate; never await a decorative animation.
    widget.onTap();
    _tapUnlock?.cancel();
    _tapUnlock = Timer(const Duration(milliseconds: 650), () {
      _navigating = false;
    });
  }

  @override
  void dispose() {
    _tapUnlock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semantic = noticeSemantic(widget.notice);
    final category = (semantic.label, semantic.background, semantic.foreground);
    final preview = feedOfficialExcerpt(widget.notice.message);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final narrow = MediaQuery.sizeOf(context).width < 350 || textScale > 1.4;
    final artSize = narrow ? 76.0 : 112.0;
    final sourceLabel = '${widget.notice.issuer}, '
      '${feedNoticeDate(widget.notice.publishedAt)}';
    final categoryContext = '. Category: ${semantic.label}';
    return ReadyTapSurface(
      onTap: _open,
      onHighlightChanged: (pressed) =>
        _paperKey.currentState?.setPressed(pressed),
      background: ReadyColors.selected,
      borderColor: const Color(0xFFC8D9FF),
      radius: 22,
      shrink: .99,
      padding: EdgeInsets.fromLTRB(narrow ? 16 : 19, 16,
        narrow ? 16 : 19, 17),
      semanticLabel: 'Read latest announcement: ${widget.notice.title}. '
        'Published by $sourceLabel$categoryContext',
      child: ExcludeSemantics(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.notice.issuer,
                    style: readyBody(12.4, color: ReadyColors.deepBlue,
                      weight: FontWeight.w900)),
                  const SizedBox(height: 5),
                  Text(feedNoticeDate(widget.notice.publishedAt),
                    style: readyBody(12, color: ReadyColors.secondary,
                      weight: FontWeight.w700)),
                ]))),
            const SizedBox(width: 6),
            LivingAnnouncementPaper(key: _paperKey,
              active: widget.active, size: artSize),
          ]),
          const SizedBox(height: 6),
          Text(widget.notice.title,
            style: readyHeading(narrow ? 21.5 : 23,
              weight: FontWeight.w600)),
          if (preview != null) ...[
            const SizedBox(height: 10),
            Text(preview, maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: readyBody(13.4, color: ReadyColors.secondary,
                weight: FontWeight.w600, height: 1.43)),
          ],
          const SizedBox(height: 18),
          const Divider(height: 1, color: Color(0xFFC8D9FF)),
          const SizedBox(height: 13),
          Wrap(alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12, runSpacing: 9,
            children: [
              if (category != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: category.$2,
                    borderRadius: BorderRadius.circular(9)),
                  child: Text(category.$1,
                    style: readyBody(11.5, color: category.$3,
                      weight: FontWeight.w900))),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Read announcement',
                  style: readyBody(12.8, color: ReadyColors.deepBlue,
                    weight: FontWeight.w900)),
                const SizedBox(width: 5),
                const Icon(Icons.arrow_outward_rounded, size: 19,
                  color: ReadyColors.deepBlue),
              ]),
            ]),
        ],
      )));
  }
}

/// Short visible excerpt from the *actual* official body, with only whitespace
/// normalized. Never synthesizes or infers an interpretation of a notice.
String? feedOfficialExcerpt(String message) {
  final clean = message.trim().replaceAll(RegExp(r'\s+'), ' ');
  return clean.isEmpty ? null : clean;
}

/// Gentle material-consistent skeleton breathing, never a generic spinner.
class _FeedSkeletonBreathing extends StatefulWidget {
  const _FeedSkeletonBreathing({required this.child});
  final Widget child;
  @override
  State<_FeedSkeletonBreathing> createState() => _FeedSkeletonBreathingState();
}

class _FeedSkeletonBreathingState extends State<_FeedSkeletonBreathing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1350))..repeat(reverse: true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (readyReduceMotion(context)) _pulse.stop();
    else if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
  }

  @override
  void dispose() { _pulse.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _pulse,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: readyReduceMotion(context) ? 1 : .70 + .30 * _pulse.value,
      child: child),
  );
}
