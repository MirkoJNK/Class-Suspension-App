import 'package:flutter/material.dart';
import '../../domain/home_models.dart';
import '../../theme/ready_theme.dart';
import '../../theme/announcement_semantics.dart';
import '../home/home_ui_parts.dart';

const _shortMonths = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _longMonths = <String>[
  'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
  'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER',
];

/// Use the same Manila date convention as Home and Announcement Details.
String feedNoticeDate(DateTime publishedAt) {
  final local = inManila(publishedAt);
  return '${_shortMonths[local.month - 1]} ${local.day}, ${local.year}';
}

String feedNoticeMonth(DateTime publishedAt) {
  final local = inManila(publishedAt);
  return '${_longMonths[local.month - 1]} ${local.year}';
}

/// Equal-weight rows for recent, historical and searched notices.
class FeedCompactNoticeRow extends StatelessWidget {
  const FeedCompactNoticeRow({super.key, required this.notice,
    required this.onTap, this.withBorder = true, this.now});

  final HomeNotice notice;
  final VoidCallback onTap;
  final bool withBorder;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width < 345;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final type = notice.typeLabel;
    final semantic = noticeSemantic(notice);
    final upcoming = noticeStartsLater(notice, now ?? DateTime.now());
    final metadata = type == null
      ? '${notice.issuer} — ${feedNoticeDate(notice.publishedAt)}'
      : '${notice.issuer} — $type — ${feedNoticeDate(notice.publishedAt)}';
    return ReadyTapSurface(
      onTap: onTap,
      background: ReadyColors.surface,
      borderColor: withBorder ? ReadyColors.edge : null,
      radius: 15,
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      semanticLabel: 'Read announcement: ${notice.title}. $metadata',
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(notice.title,
              style: readyBody(14.5, weight: FontWeight.w900, height: 1.27)),
            const SizedBox(height: 5),
            Text.rich(TextSpan(children: [
              TextSpan(text: notice.issuer, style: readyBody(11.8,
                color: ReadyColors.secondary, weight: FontWeight.w700)),
              if (type != null) ...[
                TextSpan(text: ' — ', style: readyBody(11.8, color: ReadyColors.secondary)),
                TextSpan(text: type, style: readyBody(11.8,
                  color: semantic.foreground, weight: FontWeight.w900)),
              ],
              TextSpan(text: ' — ${feedNoticeDate(notice.publishedAt)}',
                style: readyBody(11.8, color: ReadyColors.secondary,
                  weight: FontWeight.w700)),
              if (upcoming) TextSpan(text: ' — Starts later',
                style: readyBody(11.8, color: ReadyColors.deepBlue,
                  weight: FontWeight.w800)),
            ]), maxLines: small || largeText ? 3 : 2,
              overflow: TextOverflow.ellipsis),
          ])),
        const SizedBox(width: 9),
        const Icon(Icons.chevron_right_rounded, size: 19,
          color: ReadyColors.secondary),
      ]),
    );
  }
}
