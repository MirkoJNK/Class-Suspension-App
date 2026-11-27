import '../../domain/home_models.dart';
import '../../domain/setup_selection.dart';

/// User-visible grouping, independent of untrusted title/keyword heuristics.
enum FeedCategory { all, suspensions, other }

extension FeedCategoryTitle on FeedCategory {
  String get label => switch (this) {
    FeedCategory.all => 'All',
    FeedCategory.suspensions => 'Class updates',
    FeedCategory.other => 'Other notices',
  };
}

class FeedQuery {
  const FeedQuery({this.search = '', this.category = FeedCategory.all});
  final String search;
  final FeedCategory category;
}

class FeedSlice {
  const FeedSlice({required this.items, required this.total, this.nextCursor});
  final List<HomeNotice> items;
  final int total;
  /// Offset-based cursor for the locally available *complete* source collection.
  /// It is not a deployed server/network pagination endpoint.
  final int? nextCursor;
}

bool feedMatchesCategory(HomeNotice notice, FeedCategory category) =>
    switch (category) {
      FeedCategory.all => true,
      FeedCategory.suspensions => notice.isClassUpdate,
      FeedCategory.other => notice.typeLabel != null && !notice.isClassUpdate,
    };

String _searchText(String input) => input.toLowerCase().trim()
    .replaceAll(RegExp(r'\s+'), ' ');

bool feedMatchesNotice(HomeNotice notice, FeedQuery query) {
  if (!feedMatchesCategory(notice, query.category)) return false;
  final q = _searchText(query.search);
  if (q.isEmpty) return true;
  // Match the entire official content, not a card-only preview.
  final haystack = _searchText('${notice.title} ${notice.message} '
    '${notice.issuer} ${notice.typeLabel ?? ''} ${notice.arrangement?.label ?? ''}');
  return haystack.contains(q);
}

/// Stable newest-first ordering from the *complete authorized collection*.
/// Scope validation still applies to cached/debug records; never infer all
/// campuses from a blank scope or guess unknown categories.
List<HomeNotice> filterFeedArchive(List<HomeNotice> available,
    StudentProfile profile, FeedQuery query) {
  final byId = <String, HomeNotice>{};
  for (final item in available) {
    if (!item.appliesTo(profile) || !feedMatchesNotice(item, query)) continue;
    final former = byId[item.id];
    if (former == null || item.publishedAt.isAfter(former.publishedAt)) {
      byId[item.id] = item;
    }
  }
  return byId.values.toList(growable: false)
    ..sort((a, b) {
      final dateOrder = b.publishedAt.compareTo(a.publishedAt);
      return dateOrder != 0 ? dateOrder : a.id.compareTo(b.id);
    });
}

/// Whole authoritative collection adapter; paginates local presentation only.
/// Backend cursor pagination/search is NOT implemented by HomeDataSource.
FeedSlice sliceFeedArchive(List<HomeNotice> filtered, {
  int offset = 0, int limit = 24,
}) {
  final start = offset.clamp(0, filtered.length).toInt();
  final end = (start + limit).clamp(start, filtered.length).toInt();
  return FeedSlice(
    items: filtered.sublist(start, end),
    total: filtered.length,
    nextCursor: end < filtered.length ? end : null,
  );
}
