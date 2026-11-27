import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../domain/home_models.dart';
import '../../domain/setup_selection.dart';
import '../../theme/ready_theme.dart';
import '../home/home_ui_parts.dart';
import 'feed_notice_components.dart';
import 'feed_query.dart';

/// A quiet, deliberately paged history route. The trusted data collection is
/// provided by the existing Home/Feed flow; pagination is presentation-only.
class OlderAnnouncementsScreen extends StatefulWidget {
  const OlderAnnouncementsScreen({super.key, required this.profile,
    required this.source, required this.category,
    required this.onOpenNotice, this.cached = false, this.reservedIds, this.clock});

  final StudentProfile profile;
  final ValueListenable<List<HomeNotice>> source;
  final FeedCategory category;
  final ValueChanged<HomeNotice> onOpenNotice;
  final bool cached;
  final DateTime Function()? clock;
  /// Precisely the currently visible main Feed rows, when supplied.
  final Set<String>? reservedIds;

  @override
  State<OlderAnnouncementsScreen> createState() =>
    _OlderAnnouncementsScreenState();
}

class _OlderAnnouncementsScreenState extends State<OlderAnnouncementsScreen> {
  static const int _pageSize = 12;
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  int _visibleCount = _pageSize;

  @override
  void initState() {
    super.initState();
    _search.addListener(_searchChanged);
  }

  void _searchChanged() {
    if (!mounted) return;
    setState(() => _visibleCount = _pageSize);
    if (_scroll.hasClients && _scroll.offset > 0) {
      // Let this frame's row count settle before rewinding the list.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    _search.removeListener(_searchChanged);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<HomeNotice> _olderItems(List<HomeNotice> all) {
    // The primary four are reserved from the COMPLETE category selection,
    // before evaluating the history search. Searching cannot accidentally
    // promote a recent notice into history or conceal old matches.
    final chronological = filterFeedArchive(all, widget.profile,
      FeedQuery(category: widget.category));
    if (widget.reservedIds != null) {
      return chronological.where((n) => !widget.reservedIds!.contains(n.id))
        .toList(growable: false);
    }
    if (chronological.length <= 4) return const <HomeNotice>[];
    return chronological.sublist(4);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ReadyColors.canvas,
      body: SafeArea(bottom: false, child: Column(children: [
        _header(context),
        Expanded(child: ValueListenableBuilder<List<HomeNotice>>(
          valueListenable: widget.source,
          builder: (context, all, _) {
            final older = _olderItems(all);
            final query = FeedQuery(search: _search.text,
              category: widget.category);
            final matching = older.where((notice) =>
              feedMatchesNotice(notice, query)).toList(growable: false);
            final slice = sliceFeedArchive(matching, limit: _visibleCount);
            final entries = <Object>[];
            String? previousMonth;
            for (final notice in slice.items) {
              final month = feedNoticeMonth(notice.publishedAt);
              if (month != previousMonth) {
                entries.add(month);
                previousMonth = month;
              }
              entries.add(notice);
            }
            final cached = widget.cached || all.any((n) => n.cached);
            final noResults = matching.isEmpty;
            return CustomScrollView(
              key: const PageStorageKey<String>('ready-older-history-scroll'),
              controller: _scroll,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(child: _centered(Padding(
                  padding: const EdgeInsets.fromLTRB(23, 22, 23, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Find previous updates from your school',
                        style: readyBody(13.5,
                          color: ReadyColors.secondary)),
                      const SizedBox(height: 17),
                      TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        style: readyBody(15),
                        decoration: InputDecoration(
                          hintText: 'Search previous announcements',
                          prefixIcon: const Icon(Icons.search_rounded,
                            size: 21),
                          suffixIcon: _search.text.isEmpty ? null : IconButton(
                            tooltip: 'Clear history search',
                            onPressed: _search.clear,
                            icon: const Icon(Icons.close_rounded, size: 19)),
                        )),
                      if (widget.category != FeedCategory.all) ...[
                        const SizedBox(height: 12),
                        Text('Showing ${widget.category.label.toLowerCase()}',
                          style: readyBody(12.5,
                            color: ReadyColors.secondary,
                            weight: FontWeight.w800)),
                      ],
                      if (cached) ...[
                        const SizedBox(height: 14),
                        Row(children: [
                          const Icon(Icons.cloud_off_outlined,
                            size: 16, color: ReadyColors.secondary),
                          const SizedBox(width: 7),
                          Text('Last known information',
                            style: readyBody(12.5,
                              color: ReadyColors.secondary,
                              weight: FontWeight.w800)),
                        ]),
                      ],
                    ])))),
                if (noResults)
                  SliverToBoxAdapter(child: _centered(Padding(
                    padding: const EdgeInsets.fromLTRB(23, 46, 23, 20),
                    child: Column(children: [
                      const Icon(Icons.manage_search_rounded,
                        size: 44, color: ReadyColors.deepBlue),
                      const SizedBox(height: 13),
                      Text(_search.text.trim().isEmpty
                          ? 'No older announcements'
                          : 'No matching older announcements',
                        textAlign: TextAlign.center,
                        style: readyHeading(20)),
                    ]))))
                else SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    if (entry is String) {
                      return _centered(Padding(
                        key: ValueKey<String>('history-month-$entry'),
                        padding: EdgeInsets.fromLTRB(23,
                          index == 0 ? 5 : 19, 23, 11),
                        child: Text(entry, style: readyBody(12,
                          color: ReadyColors.secondary,
                          weight: FontWeight.w900))));
                    }
                    final notice = entry as HomeNotice;
                    return _centered(Padding(
                      key: ValueKey<String>('history-${notice.id}'),
                      padding: const EdgeInsets.fromLTRB(23, 0, 23, 8),
                      child: FeedCompactNoticeRow(
                        notice: notice, now: widget.clock?.call(),
                        onTap: () => widget.onOpenNotice(notice)),
                    ));
                  },
                ),
                if (slice.nextCursor != null)
                  SliverToBoxAdapter(child: _centered(Padding(
                    padding: const EdgeInsets.fromLTRB(23, 10, 23, 8),
                    child: ReadyTapSurface(
                      onTap: () => setState(() => _visibleCount =
                        (_visibleCount + _pageSize)
                          .clamp(0, matching.length).toInt()),
                      background: ReadyColors.selected,
                      radius: 15,
                      semanticLabel: 'Load more announcements',
                      child: Row(mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(child: Text('Load more announcements',
                            textAlign: TextAlign.center,
                            style: readyBody(14,
                              weight: FontWeight.w900,
                              color: ReadyColors.deepBlue))),
                          const SizedBox(width: 8),
                          const Icon(Icons.expand_more_rounded,
                            size: 20, color: ReadyColors.deepBlue),
                        ]))))),
                if (!noResults && slice.nextCursor == null)
                  SliverToBoxAdapter(child: _centered(Padding(
                    padding: const EdgeInsets.fromLTRB(23, 14, 23, 8),
                    child: Center(child: Text('End of announcements',
                      style: readyBody(12.5,
                        color: ReadyColors.secondary)))))),
                const SliverToBoxAdapter(child: SizedBox(height: 34)),
              ],
            );
          },
        )),
      ])),
    );
  }

  Widget _header(BuildContext context) => Container(
    height: 64,
    decoration: const BoxDecoration(color: ReadyColors.canvas,
      border: Border(bottom: BorderSide(color: ReadyColors.edge))),
    child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 19),
        child: Row(children: [
          ReadyTapSurface(
            semanticLabel: 'Back to Feed',
            onTap: () => Navigator.of(context).maybePop(),
            background: ReadyColors.surface,
            borderColor: ReadyColors.edge,
            radius: 13,
            padding: EdgeInsets.zero,
            child: const SizedBox(width: 46, height: 46,
              child: Icon(Icons.arrow_back_rounded,
                color: ReadyColors.ink, size: 23))),
          const SizedBox(width: 13),
          Expanded(child: Text('Older announcements',
            maxLines: 2, style: readyHeading(20))),
        ])))),
  );

  Widget _centered(Widget child) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 580), child: child));
}
