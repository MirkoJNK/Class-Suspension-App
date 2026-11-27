import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../domain/home_models.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/living_illustrations.dart';

const _dangerInk = Color(0xFF0E1117);
// Dedicated high-contrast metadata inks for saturated status surfaces.
// Headline ink and the existing semantic hero backgrounds remain unchanged.
const _greenMetaInk = Color(0xFF0B2B1C);
const _redMetaInk = Color(0xFF16090D);
const _amberMetaInk = Color(0xFF30210F);

const _amber = ReadyColors.partialAmber;
const _neutral = Color(0xFFD9DFE7);
const _urgentWash = Color(0xFFFFF0EF);
const _urgentInk = Color(0xFF86212A);

DateTime inManila(DateTime value) => value.toUtc().add(const Duration(hours: 8));
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String todayInManila([DateTime? now]) {
  final local = inManila(now ?? DateTime.now());
  return '${_days[local.weekday - 1]}, ${_months[local.month - 1]} ${local.day}';
}

String formatChecked(DateTime? at) {
  if (at == null) return 'Not yet checked';
  final local = inManila(at);
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minutes = local.minute.toString().padLeft(2, '0');
  return '$hour:$minutes ${local.hour >= 12 ? 'PM' : 'AM'}';
}

String formatNoticeTime(DateTime at) {
  final local = inManila(at);
  return '${_months[local.month - 1]} ${local.day}, ${formatChecked(at)}';
}

/// Shared effective-period presentation for full and partial suspensions.
/// Exact times are shown only when supplied; coarse official wording is
/// displayed verbatim only when neither exact timestamp is available.
String? formatStatusEffectivePeriod(HomeStatus status) {
  final officialText = status.effectivePeriodText?.trim();
  if (officialText != null && officialText.isNotEmpty &&
      officialText.toLowerCase() == 'whole day') return officialText;
  final start = status.effectiveStart;
  final end = status.effectiveEnd;
  if (start != null) {
    final endText = end != null && !end.isBefore(start)
      ? ' until ${formatNoticeTime(end)}' : '';
    return 'Effective from ${formatNoticeTime(start)}$endText';
  }
  if (end != null) return 'Effective until ${formatNoticeTime(end)}';
  return officialText == null || officialText.isEmpty ? null : officialText;
}

Color statusColor(ClassState state) => switch (state) {
  ClassState.ongoing => ReadyColors.green,
  ClassState.suspended => ReadyColors.error,
  ClassState.partial => _amber,
  ClassState.waiting => _neutral,
  ClassState.unavailable => _neutral,
};

Color statusInk(ClassState state) => switch (state) {
  ClassState.ongoing => const Color(0xFF143E2C),
  ClassState.suspended => _dangerInk,
  _ => ReadyColors.ink,
};

Color statusMetadataInk(ClassState state) => switch (state) {
  ClassState.ongoing => _greenMetaInk,
  ClassState.suspended => _redMetaInk,
  ClassState.partial => _amberMetaInk,
  _ => ReadyColors.ink,
};

/// Shared low-risk touch treatment: one pressed transform, no generic splash
/// or unrelated full-screen animation. InkWell retains keyboard/focus input.
class ReadyTapSurface extends StatefulWidget {
  const ReadyTapSurface({super.key, required this.child, required this.onTap,
    this.background = ReadyColors.surface, this.borderColor,
    this.radius = 16, this.padding = const EdgeInsets.all(12),
    this.semanticLabel, this.shrink = .976, this.onHighlightChanged});
  final Widget child;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHighlightChanged;
  final Color background;
  final Color? borderColor;
  final double radius, shrink;
  final EdgeInsets padding;
  final String? semanticLabel;

  @override
  State<ReadyTapSurface> createState() => _ReadyTapSurfaceState();
}

class _ReadyTapSurfaceState extends State<ReadyTapSurface> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final reduce = readyReduceMotion(context);
    return AnimatedScale(
      scale: pressed && !reduce ? widget.shrink : 1,
      duration: Duration(milliseconds: pressed ? 115 : 180),
      curve: Curves.easeOutCubic,
      child: Material(color: widget.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          side: widget.borderColor == null ? BorderSide.none : BorderSide(color: widget.borderColor!)),
        clipBehavior: Clip.antiAlias,
        child: Semantics(label: widget.semanticLabel, button: widget.onTap != null,
          child: InkWell(onTap: widget.onTap,
            onHighlightChanged: (value) {
              if (mounted) setState(() => pressed = value);
              widget.onHighlightChanged?.call(value);
            },
            splashColor: const Color(0x99E6EEFF),
            highlightColor: const Color(0x85E6EEFF),
            focusColor: ReadyColors.selected,
            borderRadius: BorderRadius.circular(widget.radius),
            child: Padding(padding: widget.padding, child: widget.child)))));
  }
}

class RefreshAction extends StatefulWidget {
  const RefreshAction({super.key, required this.refreshing, required this.onPressed,
    this.tint = ReadyColors.selected, this.iconColor = ReadyColors.deepBlue});
  final bool refreshing;
  final VoidCallback onPressed;
  final Color tint, iconColor;
  @override
  State<RefreshAction> createState() => _RefreshActionState();
}

class _RefreshActionState extends State<RefreshAction> with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1020));
  @override
  void initState() {super.initState(); if (widget.refreshing) motion.repeat();}
  @override
  void didUpdateWidget(covariant RefreshAction old) {
    super.didUpdateWidget(old);
    if (widget.refreshing && !old.refreshing) motion.repeat();
    if (!widget.refreshing && old.refreshing) {motion.stop(); motion.reset();}
  }
  @override
  void dispose() {motion.dispose(); super.dispose();}
  @override
  Widget build(BuildContext context) => Tooltip(message: 'Refresh class status',
    child: ReadyTapSurface(onTap: widget.refreshing ? null : widget.onPressed,
      background: widget.tint, radius: 16,
      padding: const EdgeInsets.all(15), semanticLabel: widget.refreshing
        ? 'Checking updates' : 'Refresh class status',
      child: RotationTransition(turns: readyReduceMotion(context)
        ? const AlwaysStoppedAnimation(0) : motion,
        child: Icon(Icons.refresh_rounded, color: widget.iconColor, size: 24))));
}

class StatusHero extends StatelessWidget {
  const StatusHero({super.key, required this.status, required this.phase,
    required this.refreshing, required this.onRefresh, required this.onPrimary,
    required this.hasDetails, required this.errorMessage});
  final HomeStatus? status;
  final LoadPhase phase;
  final bool refreshing, hasDetails;
  final VoidCallback onRefresh, onPrimary;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final state = status?.state ?? ClassState.unavailable;
    final ink = statusInk(state);
    final metaInk = statusMetadataInk(state);
    final loaded = phase != LoadPhase.loading || status != null;
    final title = !loaded ? 'Checking class status'
      : phase == LoadPhase.error && status == null ? 'Status unavailable'
      : status?.title ?? 'Status unavailable';
    final sub = state == ClassState.suspended
      ? switch (status?.deliveryMode) {
          'full_suspension' => 'Full suspension',
          'online_asynchronous' => 'Online asynchronous',
          'online_synchronous' => 'Online synchronous',
          _ => null,
        }
      : status?.affectedScope;
    final effectivePeriod = status == null ? null : formatStatusEffectivePeriod(status!);
    final isCached = phase == LoadPhase.offline || status?.cached == true;
    final background = isCached || (phase == LoadPhase.error && status == null)
      ? _neutral : statusColor(state);
    final primaryLabel = hasDetails ? 'View details' : 'See updates';

    return AnimatedContainer(duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(color: background,
        borderRadius: BorderRadius.circular(24)),
      padding: const EdgeInsets.fromLTRB(19, 19, 17, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Class status', style: readyBody(13,
              color: ink, weight: FontWeight.w800)),
            const SizedBox(height: 9),
            AnimatedSwitcher(duration: const Duration(milliseconds: 210),
              child: Text(title, key: ValueKey(title),
                style: readyHeading(MediaQuery.textScalerOf(context).scale(32) > 44 ? 27 : 32,
                    weight: FontWeight.w600).copyWith(color: ink),
                softWrap: true)),
            if (isCached) ...[
              const SizedBox(height: 7),
              Text('Last known status', style: readyBody(12,
                color: ink, weight: FontWeight.w800)),
            ],
          ])),
          const SizedBox(width: 4),
          Flexible(flex: 0, child: LayoutBuilder(builder: (context, _) {
            final scaled = MediaQuery.textScalerOf(context).scale(16) > 24;
            final size = scaled ? 90.0 : 122.0;
            return SizedBox(width: size, height: size * .875,
              child: Stack(alignment: Alignment.center, children: [
                AnimatedSwitcher(
                  duration: readyReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 290),
                  switchInCurve: Curves.easeOutCubic,
                  child: LivingSchoolScene(key: ValueKey(state), state: state, size: size)),
              ]));
          })),
        ]),
        if (sub != null && sub.isNotEmpty) ...[
          const SizedBox(height: 7),
          Text(sub, style: readyBody(13.5, color: ink, weight: FontWeight.w800)),
        ],
        if (effectivePeriod != null) ...[
          const SizedBox(height: 4),
          Text(effectivePeriod, softWrap: true,
            style: readyBody(13, color: metaInk,
              weight: FontWeight.w700, height: 1.44)),
        ],
        const SizedBox(height: 13),
        if (status?.issuer != null) _infoLine(Icons.account_balance_outlined,
          'Source: ${status!.issuer!}', metaInk),
        if (status?.checkedAt != null) ...[
          const SizedBox(height: 4),
          _infoLine(Icons.schedule_rounded,
            '${isCached ? 'Last checked (cached)' : 'Last checked'}: ${formatNoticeTime(status!.checkedAt!)}', metaInk),
        ],
        if (status == null || phase == LoadPhase.error) ...[
          const SizedBox(height: 4),
          _infoLine(Icons.info_outline_rounded,
            errorMessage ?? (loaded ? 'We could not check the latest official status' : 'Contacting the official service'), metaInk),
        ],
        if (refreshing && status != null) ...[
          const SizedBox(height: 5),
          Text('Checking for updates…', style: readyBody(12.5,
            color: ink, weight: FontWeight.w700)),
        ],
        const SizedBox(height: 14),
        Container(height: 1, color: const Color(0x30202735)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: ReadyTapSurface(onTap: onPrimary,
            background: ReadyColors.deepBlue, radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
            semanticLabel: primaryLabel,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(primaryLabel, maxLines: 2,
                style: readyBody(15.5, color: Colors.white,
                  weight: FontWeight.w800), textAlign: TextAlign.center)),
              const SizedBox(width: 7),
              const Icon(Icons.arrow_outward_rounded, size: 18, color: Colors.white),
            ]))),
          const SizedBox(width: 10),
          RefreshAction(refreshing: refreshing, onPressed: onRefresh,
            tint: const Color(0xFFF1F6FC), iconColor: ReadyColors.deepBlue),
        ]),
      ]));
  }

  Widget _infoLine(IconData icon, String text, Color ink) =>
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, color: ink, size: 17)),
      const SizedBox(width: 7),
      Expanded(child: Text(text, style: readyBody(13,
        color: ink, weight: FontWeight.w700, height: 1.44))),
    ]);
}

class EmergencyCard extends StatelessWidget {
  const EmergencyCard({super.key, required this.notice, required this.onOpen,
    this.cached = false});
  final HomeNotice notice;
  final VoidCallback onOpen;
  final bool cached;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: _urgentWash,
      border: Border.all(color: ReadyColors.error, width: 1.5),
      borderRadius: BorderRadius.circular(20)),
    padding: const EdgeInsets.all(15),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.warning_amber_rounded, color: _urgentInk, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(cached ? 'LAST KNOWN EMERGENCY ALERT' : 'OFFICIAL EMERGENCY ALERT',
              style: readyBody(11, color: _urgentInk, weight: FontWeight.w900))),
          ]),
          const SizedBox(height: 7),
          Text(notice.title, style: readyHeading(21).copyWith(color: ReadyColors.ink)),
          const SizedBox(height: 5),
          if (notice.affectedScope != null)
            Text(notice.affectedScope!, style: readyBody(12.8, color: ReadyColors.ink)),
        ])),
        const SizedBox(width: 8),
        const LivingSchoolScene(state: ClassState.suspended,
          emergency: true, size: 83),
      ]),
      const SizedBox(height: 8),
      Text(notice.message, style: readyBody(12.7, color: ReadyColors.ink)),
      const SizedBox(height: 8),
      Text('${notice.issuer} | ${formatNoticeTime(notice.publishedAt)}',
        style: readyBody(11.5, color: _urgentInk)),
      if (notice.effectiveEnd != null) Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text('Effective until ${formatNoticeTime(notice.effectiveEnd!)}',
          style: readyBody(11.5, color: _urgentInk))),
      const SizedBox(height: 12),
      ReadyTapSurface(onTap: onOpen, background: _urgentInk, radius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Read emergency alert', style: readyBody(14.5,
            color: Colors.white, weight: FontWeight.w800)),
          const SizedBox(width: 7),
          const Icon(Icons.arrow_outward_rounded, size: 17, color: Colors.white),
        ])),
    ]));
}

class LatestUpdatesSection extends StatelessWidget {
  const LatestUpdatesSection({super.key, required this.notices,
    required this.phase, required this.onAll, required this.onOpen,
    this.onRetry});
  final List<HomeNotice>? notices;
  final LoadPhase phase;
  final VoidCallback onAll;
  final ValueChanged<HomeNotice> onOpen;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final items = notices ?? const <HomeNotice>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text('Latest updates', style: readyHeading(22))),
        TextButton.icon(onPressed: onAll,
          label: Text('View all', style: readyBody(13.5,
            color: ReadyColors.deepBlue, weight: FontWeight.w800)),
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward_rounded, size: 17)),
      ]),
      const SizedBox(height: 5),
      if (phase == LoadPhase.loading && items.isEmpty) ...[
        _placeholderRow(), const SizedBox(height: 10), _placeholderRow(),
      ] else if (items.isNotEmpty) ...[
        for (var i = 0; i < math.min(2, items.length); i++) ...[
          if (i > 0) const SizedBox(height: 10),
          AnnouncementRow(notice: items[i], onTap: () => onOpen(items[i])),
        ],
        if (phase == LoadPhase.offline) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Previously checked updates. You are offline.',
            style: readyBody(12, color: ReadyColors.secondary))),
      ] else if (phase == LoadPhase.ready || phase == LoadPhase.empty) ...[
        Row(children: [
          const LivingEmptyUpdates(), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('No updates yet', style: readyBody(15, weight: FontWeight.w800)),
            Text('No matching announcements were returned',
              style: readyBody(12.5, color: ReadyColors.secondary)),
          ])),
        ]),
      ] else ...[
        ReadyTapSurface(onTap: onRetry, background: ReadyColors.surface,
          borderColor: ReadyColors.edge,
          child: Row(children: [
            const LivingEmptyUpdates(), const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Updates unavailable', style: readyBody(14.5,
                weight: FontWeight.w800)),
              Text('Try again', style: readyBody(12.5,
                color: ReadyColors.deepBlue, weight: FontWeight.w700)),
            ])),
            const Icon(Icons.refresh_rounded, color: ReadyColors.deepBlue),
          ])),
      ],
    ]);
  }

  Widget _placeholderRow() => Container(height: 84,
    decoration: BoxDecoration(color: ReadyColors.surface,
      border: Border.all(color: ReadyColors.edge),
      borderRadius: BorderRadius.circular(16)),
    padding: const EdgeInsets.all(15),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(height: 10, width: 165, decoration: BoxDecoration(
        color: ReadyColors.lightTrack, borderRadius: BorderRadius.circular(9))),
      const SizedBox(height: 9),
      Container(height: 8, width: 100, decoration: BoxDecoration(
        color: ReadyColors.selected, borderRadius: BorderRadius.circular(8))),
      const SizedBox(height: 7),
      Container(height: 8, width: 118, decoration: BoxDecoration(
        color: ReadyColors.selected, borderRadius: BorderRadius.circular(8))),
    ]));
}

class AnnouncementRow extends StatelessWidget {
  const AnnouncementRow({super.key, required this.notice, required this.onTap});
  final HomeNotice notice;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ReadyTapSurface(
    background: ReadyColors.surface, borderColor: ReadyColors.edge,
    onTap: onTap, padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
    semanticLabel: 'Open announcement ${notice.title}',
    child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(notice.title, style: readyBody(15, weight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(notice.issuer, style: readyBody(12.5, color: ReadyColors.secondary)),
        const SizedBox(height: 2),
        Text('${notice.cached ? 'Cached | ' : ''}${formatNoticeTime(notice.publishedAt)}',
          style: readyBody(12, color: ReadyColors.secondary)),
      ])),
      const SizedBox(width: 7),
      const Icon(Icons.chevron_right_rounded, color: ReadyColors.deepBlue, size: 23),
    ]));
}

class WeatherCard extends StatelessWidget {
  const WeatherCard({super.key, required this.weather,
    required this.phase, required this.location, required this.onForecast,
    this.onRetry, this.showForecastAction = true});
  final HomeWeather? weather;
  final LoadPhase phase;
  final String location;
  final VoidCallback onForecast;
  final bool showForecastAction;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final live = weather != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 13),
      decoration: BoxDecoration(color: ReadyColors.weather,
        borderRadius: BorderRadius.circular(21)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Weather in ${weather?.city ?? (location.isEmpty ? 'your campus city' : location)}',
              style: readyBody(12.5, color: ReadyColors.secondary,
                weight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(live ? '${weather!.celsius.round()}°C' : '--°C',
              style: readyHeading(31)),
            const SizedBox(height: 3),
            Text(live ? weather!.description : phase == LoadPhase.loading
              ? 'Checking weather' : 'Weather unavailable',
              style: readyBody(14.5, weight: FontWeight.w800)),
          ])),
          const SizedBox(width: 7),
          AnimatedSwitcher(
            duration: readyReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 290),
            child: LivingWeatherScene(key: ValueKey(weather?.condition),
              condition: weather?.condition ?? WeatherCondition.unknown, size: 105)),
        ]),
        const SizedBox(height: 10),
        Container(height: 1, color: const Color(0xFFC9E4F8)),
        const SizedBox(height: 9),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (phase == LoadPhase.error || phase == LoadPhase.offline)
            TextButton.icon(onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text('Retry', style: readyBody(12.5,
                color: ReadyColors.deepBlue, weight: FontWeight.w800)))
          else if (showForecastAction) TextButton.icon(onPressed: onForecast,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_outward_rounded, size: 17),
            label: Text('Forecast', style: readyBody(13,
              color: ReadyColors.deepBlue, weight: FontWeight.w800))),
        ]),
      ]));
  }
}
