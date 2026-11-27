import '../../domain/home_models.dart';

/// Presentation selector. Publication recency does not mean currently effective.
/// Receives an already scoped/published collection from filterFeedArchive.
class FeedEffectiveSelection {
  const FeedEffectiveSelection({required this.featured, required this.others});
  final HomeNotice? featured;
  final List<HomeNotice> others;
}

FeedEffectiveSelection selectEffectiveFeed(List<HomeNotice> visible, DateTime now,
    {bool Function(HomeNotice)? isEffective}) {
  final ordered = List<HomeNotice>.of(visible)..sort((a, b) {
    final published = b.publishedAt.compareTo(a.publishedAt);
    return published != 0 ? published : a.id.compareTo(b.id);
  });
  HomeNotice? featured;
  for (final n in ordered) {
    if (isEffective?.call(n) ?? noticeCurrentlyEffective(n, now)) {
      featured = n;
      break;
    }
  }
  return FeedEffectiveSelection(
    featured: featured,
    others: List.unmodifiable(ordered.where((n) => n.id != featured?.id)),
  );
}

/// Next exact/date-only effective boundary for UI reevaluation, without
/// polling the network or turning a date-only notice into a displayed time.
DateTime? nextFeedBoundary(List<HomeNotice> visible, DateTime now) {
  DateTime? best;
  void candidate(DateTime? at) {
    if (at == null || !at.isAfter(now)) return;
    if (best == null || at.isBefore(best!)) best = at;
  }
  for (final n in visible.where((n) => n.isPublishedVisible)) {
    candidate(n.effectiveStart);
    candidate(n.effectiveEnd);
    if (n.effectiveStartDate != null) {
      final value = DateTime.parse(n.effectiveStartDate!);
      candidate(DateTime.utc(value.year, value.month, value.day)
        .subtract(const Duration(hours: 8)));
      final end = DateTime.parse(n.effectiveEndDate ?? n.effectiveStartDate!);
      candidate(DateTime.utc(end.year, end.month, end.day + 1)
        .subtract(const Duration(hours: 8)));
    }
  }
  return best;
}
