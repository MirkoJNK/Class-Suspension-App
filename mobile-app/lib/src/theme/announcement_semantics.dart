import 'package:flutter/material.dart';
import '../domain/home_models.dart';
import 'ready_theme.dart';

/// Functional announcement semantics: type labels are always presented with
/// color, never inferred from a class-status result or title keywords.
class NoticeSemantic {
  const NoticeSemantic(this.label, this.background, this.foreground);
  final String label;
  final Color background, foreground;
}

NoticeSemantic noticeSemantic(HomeNotice notice) {
  switch (notice.announcementType) {
    case AnnouncementType.classSuspension:
      return const NoticeSemantic('Class suspension', Color(0xFFFCE5E6), Color(0xFF8F252B));
    case AnnouncementType.partialSuspension:
      return const NoticeSemantic('Partial suspension', ReadyColors.partialAmber, Color(0xFF30210F));
    case AnnouncementType.resumption:
      return const NoticeSemantic('Resumption', ReadyColors.green, Color(0xFF0B2B1C));
    case AnnouncementType.emergency:
      return const NoticeSemantic('Emergency', Color(0xFFF5D5D9), Color(0xFF761826));
    case AnnouncementType.weatherAdvisory:
      return const NoticeSemantic('Weather advisory', Color(0xFFD9F3F5), Color(0xFF16545F));
    case AnnouncementType.generalNotice:
      return const NoticeSemantic('General notice', ReadyColors.selected, ReadyColors.deepBlue);
    case null:
      break;
  }
  switch (notice.category) {
    case NoticeCategory.classSuspension:
      return const NoticeSemantic('Class suspension', Color(0xFFFCE5E6), Color(0xFF8F252B));
    case NoticeCategory.emergency:
      return const NoticeSemantic('Emergency', Color(0xFFF5D5D9), Color(0xFF761826));
    case NoticeCategory.advisory:
      return const NoticeSemantic('Advisory', ReadyColors.selected, ReadyColors.deepBlue);
    case NoticeCategory.campusClosure:
      return const NoticeSemantic('Campus closure', Color(0xFFF5D5D9), Color(0xFF761826));
    case NoticeCategory.scheduleChange:
      return const NoticeSemantic('Schedule change', ReadyColors.selected, ReadyColors.deepBlue);
    case null:
      return const NoticeSemantic('Announcement', ReadyColors.selected, ReadyColors.deepBlue);
  }
}
