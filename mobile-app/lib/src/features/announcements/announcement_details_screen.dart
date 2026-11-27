import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../data/home_data_source.dart';
import '../../domain/home_models.dart';
import '../../domain/setup_selection.dart';
import '../../domain/school.dart';
import '../../theme/ready_theme.dart';
import '../../theme/announcement_semantics.dart';
import '../../widgets/living_illustrations.dart';
import '../../widgets/tactile_button.dart';
import '../home/home_ui_parts.dart' show ReadyTapSurface, inManila;

/// One truthful, dedicated reading route. The Home/Feed dock belongs to the
/// parent route and therefore never appears inside this screen.
///
/// [loadNotice] is optional: an already-complete notice opens instantly.
/// When wired, the loader uses the existing authorized, scoped announcements
/// repository; no fabricated detail endpoint or artificial waiting state.
class AnnouncementDetailsScreen extends StatefulWidget {
  const AnnouncementDetailsScreen({super.key, this.notice, this.noticeId,
    this.profile, this.loadNotice})
      : assert(notice != null || noticeId != null);

  final HomeNotice? notice;
  final String? noticeId;
  final StudentProfile? profile;
  final Future<HomeNotice?> Function()? loadNotice;

  @override
  State<AnnouncementDetailsScreen> createState() => _AnnouncementDetailsScreenState();
}

class _AnnouncementDetailsScreenState extends State<AnnouncementDetailsScreen> {
  HomeNotice? _notice;
  LoadPhase _phase = LoadPhase.loading;
  bool _fetching = false;
  int _epoch = 0;

  String get _expectedId => widget.noticeId ?? widget.notice!.id;

  @override
  void initState() {
    super.initState();
    _notice = widget.notice;
    _phase = _notice == null ? LoadPhase.loading
      : _notice!.cached ? LoadPhase.offline : LoadPhase.ready;
    if (_notice == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  @override
  void didUpdateWidget(covariant AnnouncementDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousId = oldWidget.noticeId ?? oldWidget.notice?.id;
    if (previousId != _expectedId || oldWidget.profile != widget.profile) {
      _epoch++;
      _notice = widget.notice;
      _phase = _notice == null ? LoadPhase.loading
        : _notice!.cached ? LoadPhase.offline : LoadPhase.ready;
      _fetching = false;
      if (_notice == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _load();
        });
      }
    }
  }

  bool _applicable(HomeNotice n) => n.isPublishedVisible &&
    (widget.profile == null || n.appliesTo(widget.profile!));

  Future<void> _load() async {
    if (_fetching || widget.loadNotice == null) {
      if (_notice == null && widget.loadNotice == null && mounted) {
        setState(() => _phase = LoadPhase.error);
      }
      return;
    }
    final request = ++_epoch;
    setState(() {
      _fetching = true;
      if (_notice == null) _phase = LoadPhase.loading;
    });
    try {
      final result = await widget.loadNotice!();
      if (!mounted || request != _epoch) return;
      if (result == null || result.id != _expectedId || !_applicable(result)) {
        setState(() {
          // Retracted, out-of-scope and mismatched-ID records may not be
          // displayed as valid cached notices.
          _notice = null;
          _phase = LoadPhase.empty;
        });
      } else {
        setState(() {
          _notice = result;
          _phase = result.cached ? LoadPhase.offline : LoadPhase.ready;
        });
      }
    } on HomeDataUnavailable {
      if (!mounted || request != _epoch) return;
      setState(() {
        _notice = _notice != null && _applicable(_notice!)
          ? _notice!.asCached() : null;
        _phase = LoadPhase.offline;
      });
    } catch (_) {
      if (!mounted || request != _epoch) return;
      setState(() {
        _notice = _notice != null && _applicable(_notice!)
          ? _notice!.asCached() : null;
        _phase = _notice == null ? LoadPhase.error : LoadPhase.offline;
      });
    } finally {
      if (mounted && request == _epoch) setState(() => _fetching = false);
    }
  }

  @override
  void dispose() {
    _epoch++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
    return Scaffold(
      backgroundColor: ReadyColors.canvas,
      body: SafeArea(bottom: false, child: Column(children: [
        _stickyHeader(context),
        Expanded(child: notice != null && _applicable(notice)
          ? _article(context, notice)
          : _phase == LoadPhase.loading
            ? const _NoticeLoading()
            : _recovery(context)),
      ])),
    );
  }

  Widget _stickyHeader(BuildContext context) => Container(
    height: 64,
    decoration: const BoxDecoration(color: ReadyColors.canvas,
      border: Border(bottom: BorderSide(color: ReadyColors.edge))),
    child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 19),
        child: Row(children: [
          ReadyTapSurface(
            semanticLabel: 'Back to previous page',
            onTap: () => Navigator.of(context).maybePop(),
            background: ReadyColors.surface,
            borderColor: ReadyColors.edge,
            radius: 13,
            padding: EdgeInsets.zero,
            child: const SizedBox(width: 46, height: 46,
              child: Icon(Icons.arrow_back_rounded,
                color: ReadyColors.ink, size: 23))),
          const SizedBox(width: 13),
          Text('Announcement', style: readyHeading(20)),
        ])))),
  );

  Widget _article(BuildContext context, HomeNotice notice) {
    final scope = noticeScopeRows(notice, widget.profile);
    final period = noticeEffectiveInfo(notice);
    final categoryLabel = notice.typeLabel;
    final semantic = noticeSemantic(notice);
    final viewport = MediaQuery.sizeOf(context).width;
    final inset = viewport <= 360 ? 20.0 : 24.0;
    return ListView(
      key: ValueKey<String>('announcement-content-${notice.id}'),
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: EdgeInsets.fromLTRB(inset, 26, inset,
        MediaQuery.paddingOf(context).bottom + 44),
      children: [Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 532),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (notice.cached) ...[
            _cachedNoticeBanner(),
            const SizedBox(height: 22),
          ],
          Row(children: [
            Container(width: 44, height: 44,
              decoration: const BoxDecoration(shape: BoxShape.circle,
                color: ReadyColors.selected),
              child: const Icon(Icons.account_balance_outlined,
                color: ReadyColors.deepBlue, size: 24)),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(notice.issuer, style: readyBody(15.5,
                  weight: FontWeight.w800)),
                if (notice.issuerDescriptor != null) ...[
                  const SizedBox(height: 2),
                  Text(notice.issuerDescriptor!, style: readyBody(12.5,
                    color: ReadyColors.secondary)),
                ],
              ],
            )),
          ]),
          if (categoryLabel != null) ...[
            const SizedBox(height: 23),
            Align(alignment: Alignment.centerLeft,
              child: _categoryChip(semantic)),
          ] else const SizedBox(height: 22),
          Text(notice.title, style: readyHeading(29)),
          const SizedBox(height: 11),
          Text('Published ${formatAnnouncementTimestamp(notice.publishedAt)}',
            style: readyBody(12.7, color: ReadyColors.secondary,
              weight: FontWeight.w600)),
          if (scope.isNotEmpty) ...[
            const SizedBox(height: 27),
            Text('Applies to', style: readyBody(16.2,
              weight: FontWeight.w800)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: ReadyColors.surface,
                border: Border.all(color: ReadyColors.edge),
                borderRadius: BorderRadius.circular(17)),
              child: Column(children: [
                for (var i = 0; i < scope.length; i++) ...[
                  if (i != 0) const SizedBox(height: 15),
                  _ScopeRow(label: scope[i].label, value: scope[i].value),
                ],
              ]),
            ),
          ],
          if (period != null) ...[
            const SizedBox(height: 23),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: ReadyColors.selected,
                borderRadius: BorderRadius.circular(17)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(period.label, style: readyBody(12.6,
                    color: ReadyColors.deepBlue, weight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  Text(period.value, style: readyBody(15.3,
                    weight: FontWeight.w800, height: 1.43)),
                ]),
            ),
          ],
          const SizedBox(height: 26),
          const Divider(height: 1, thickness: 1, color: ReadyColors.edge),
          const SizedBox(height: 22),
          SelectableText(notice.message, style: readyBody(16, height: 1.55)),
        ]))),
      ],
    );
  }

  Widget _cachedNoticeBanner() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(color: const Color(0xFFF0F2F6),
      borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      const Icon(Icons.cloud_off_outlined, color: ReadyColors.secondary, size: 19),
      const SizedBox(width: 10),
      Expanded(child: Text('Last known information — Offline',
        style: readyBody(13, color: ReadyColors.ink,
          weight: FontWeight.w700))),
      if (widget.loadNotice != null) ...[
        const SizedBox(width: 8),
        ReadyTapSurface(
          onTap: _fetching ? null : _load,
          semanticLabel: 'Retry loading announcement',
          background: ReadyColors.surface,
          radius: 11,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Text(_fetching ? 'Checking' : 'Retry',
            style: readyBody(12.5, color: ReadyColors.deepBlue,
              weight: FontWeight.w800))),
      ],
    ]),
  );

  Widget _recovery(BuildContext context) {
    final source = widget.notice;
    final invalid = source != null && !_applicable(source);
    final retracted = source?.retracted == true;
    final offline = _phase == LoadPhase.offline;
    final heading = retracted ? 'Announcement unavailable'
      : invalid ? 'Not for your campus'
      : offline ? 'You’re offline'
      : 'Announcement unavailable';
    final description = retracted
      ? 'This announcement is no longer available.'
      : invalid
        ? 'This announcement does not apply to your selected school or campus.'
        : offline
          ? 'This announcement isn’t saved on this device yet.'
          : 'We couldn’t load this announcement right now.';
    return ListView(children: [
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(padding: EdgeInsets.fromLTRB(26, 70, 26,
          MediaQuery.paddingOf(context).bottom + 42),
          child: Column(children: [
            _LivingNoticeArt(offline: offline),
            const SizedBox(height: 25),
            Text(heading, textAlign: TextAlign.center,
              style: readyHeading(25)),
            const SizedBox(height: 9),
            Text(description, textAlign: TextAlign.center,
              style: readyBody(15, color: ReadyColors.secondary,
                height: 1.5)),
            if (widget.loadNotice != null && !retracted && !invalid) ...[
              const SizedBox(height: 23),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200),
                child: TactileButton(label: 'Retry',
                  busy: _fetching, onPressed: _fetching ? null : _load)),
            ],
          ]))),
      ),
    ]);
  }

  Widget _categoryChip(NoticeSemantic semantic) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: semantic.background, borderRadius: BorderRadius.circular(8)),
      child: Text(semantic.label, style: readyBody(11.8,
        color: semantic.foreground, weight: FontWeight.w800)),
    );
  }
}

/// Pure and testable summary behavior; original article body is never edited.
class NoticeScopeRow {
  const NoticeScopeRow(this.label, this.value);
  final String label, value;
}

List<NoticeScopeRow> noticeScopeRows(HomeNotice notice, StudentProfile? profile) {
  final rows = <NoticeScopeRow>[];
  if (notice.announcementType != null) {
    if (notice.issuerType == 'lgu') {
      if (notice.jurisdictionId != null) {
        final place = notice.jurisdictionId == '0730600000'
          ? 'Cebu City' : 'PSGC ${notice.jurisdictionId}';
        rows.add(NoticeScopeRow('Location', place));
      }
      if (notice.schoolSectors.isNotEmpty) {
        rows.add(NoticeScopeRow('School type', notice.schoolSectors
          .map((s) => s.name == 'public' ? 'Public' : 'Private').join(', ')));
      }
    } else if (profile != null && notice.schoolIds.contains(profile.schoolId)) {
      rows.add(NoticeScopeRow('School', profile.schoolName));
      if (notice.resolvedCampusCoverage == CampusCoverage.all) {
        rows.add(const NoticeScopeRow('Campus', 'All campuses'));
      } else if (notice.campusIds.contains(profile.campusId)) {
        rows.add(NoticeScopeRow('Your campus', profile.campusName));
      }
    }
    if (notice.levelIds.isNotEmpty) {
      final names = EducationLevel.values.where((level) =>
        notice.levelIds.contains(level.id)).map((level) => level.shortLabel).toList();
      if (names.isNotEmpty) rows.add(NoticeScopeRow('Education levels', names.join(', ')));
    }
    if (notice.isClassStatusEvidence && notice.arrangement != null) {
      rows.add(NoticeScopeRow('Class arrangement', notice.arrangement!.label));
    }
    return rows;
  }
  // Legacy entries keep their original free-text category/mode meaning.
  if (profile != null && notice.schoolIds.contains(profile.schoolId)) {
    rows.add(NoticeScopeRow('School', profile.schoolName));
  }
  if (notice.resolvedCampusCoverage == CampusCoverage.all) {
    rows.add(const NoticeScopeRow('Campus', 'All campuses'));
  } else if (profile != null && notice.resolvedCampusCoverage == CampusCoverage.targeted &&
      notice.campusIds.contains(profile.campusId)) {
    rows.add(NoticeScopeRow('Your campus', profile.campusName));
  }
  if (profile != null && notice.levelIds.contains(profile.educationLevel)) {
    final level = EducationLevel.parse(profile.educationLevel);
    rows.add(NoticeScopeRow('Education level', level.accessibleLabel));
  }
  if (notice.classMode != null && notice.classMode!.trim().isNotEmpty) {
    rows.add(NoticeScopeRow('Class mode', notice.classMode!));
  }
  return rows;
}

class NoticeEffectiveInfo {
  const NoticeEffectiveInfo(this.label, this.value);
  final String label, value;
}

const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'];

String formatAnnouncementTimestamp(DateTime timestamp) {
  final local = inManila(timestamp);
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '${_monthNames[local.month - 1]} ${local.day}, ${local.year} '
    'at $hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
}

String _calendarOnly(String iso) {
  final year = int.parse(iso.substring(0, 4));
  final month = int.parse(iso.substring(5, 7));
  final day = int.parse(iso.substring(8, 10));
  return '${_monthNames[month - 1]} $day, $year';
}

NoticeEffectiveInfo? noticeEffectiveInfo(HomeNotice notice) {
  final sd = notice.effectiveStartDate;
  final ed = notice.effectiveEndDate;
  if (sd != null && ed != null) {
    return NoticeEffectiveInfo('Effective period',
      '${_calendarOnly(sd)} – ${_calendarOnly(ed)}');
  }
  if (sd != null) return NoticeEffectiveInfo('Effective date', _calendarOnly(sd));
  if (ed != null) return NoticeEffectiveInfo('Effective until', _calendarOnly(ed));
  final start = notice.effectiveStart;
  final end = notice.effectiveEnd;
  if (start != null && end != null && !end.isBefore(start)) {
    return NoticeEffectiveInfo('Effective period',
      '${formatAnnouncementTimestamp(start)} – ${formatAnnouncementTimestamp(end)}');
  }
  if (start != null) {
    return NoticeEffectiveInfo('Effective from', formatAnnouncementTimestamp(start));
  }
  if (end != null) {
    return NoticeEffectiveInfo('Effective until', formatAnnouncementTimestamp(end));
  }
  return null;
}

class _ScopeRow extends StatelessWidget {
  const _ScopeRow({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 345 ||
      MediaQuery.textScalerOf(context).scale(14) > 22;
    final labelWidget = Text(label, style: readyBody(13.5,
      color: ReadyColors.secondary, weight: FontWeight.w600));
    final valueWidget = Text(value, style: readyBody(14,
      weight: FontWeight.w800),
      textAlign: compact ? TextAlign.start : TextAlign.end);
    return compact ? Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [labelWidget, const SizedBox(height: 3), valueWidget])
      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 104, child: labelWidget),
          const SizedBox(width: 10),
          Expanded(child: valueWidget),
        ]);
  }
}

class _NoticeLoading extends StatefulWidget {
  const _NoticeLoading();
  @override
  State<_NoticeLoading> createState() => _NoticeLoadingState();
}

class _NoticeLoadingState extends State<_NoticeLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1350))..repeat(reverse: true);
  @override
  void dispose() {_pulse.dispose(); super.dispose();}

  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    return TickerMode(enabled: !reduced, child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 44),
      children: [Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 532),
        child: AnimatedBuilder(animation: _pulse, builder: (context, _) {
          final fill = Color.lerp(const Color(0xFFE3E7ED),
            const Color(0xFFF1F3F6), reduced ? .55 : _pulse.value)!;
          Widget line(double w, double h, {double radius = 9}) => Align(
            alignment: Alignment.centerLeft,
            child: Container(height: h, width: w,
              decoration: BoxDecoration(color: fill,
                borderRadius: BorderRadius.circular(radius))));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Container(width: 44, height: 44,
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle)),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                line(152, 14), const SizedBox(height: 8), line(104, 9),
              ])]),
            const SizedBox(height: 27), line(112, 25, radius: 8),
            const SizedBox(height: 19), line(272, 26),
            const SizedBox(height: 10), line(238, 26),
            const SizedBox(height: 13), line(210, 10),
            const SizedBox(height: 32), line(80, 13),
            const SizedBox(height: 12), Container(height: 150,
              decoration: BoxDecoration(color: fill,
                borderRadius: BorderRadius.circular(17))),
            const SizedBox(height: 24), Container(height: 72,
              decoration: BoxDecoration(color: fill,
                borderRadius: BorderRadius.circular(17))),
            const SizedBox(height: 28), line(292, 11),
            const SizedBox(height: 13), line(260, 11),
            const SizedBox(height: 13), line(220, 11),
          ]);
        })),
      )],
    ));
  }
}

class _LivingNoticeArt extends StatefulWidget {
  const _LivingNoticeArt({required this.offline});
  final bool offline;
  @override
  State<_LivingNoticeArt> createState() => _LivingNoticeArtState();
}

class _LivingNoticeArtState extends State<_LivingNoticeArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _float = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 3400))..repeat(reverse: true);
  @override
  void dispose() {_float.dispose(); super.dispose();}

  @override
  Widget build(BuildContext context) {
    final reduced = readyReduceMotion(context);
    return TickerMode(enabled: !reduced, child: Semantics(
      label: widget.offline ? 'Illustrated paper and disconnected signal'
        : 'Illustrated unavailable document', image: true,
      child: AnimatedBuilder(animation: _float, builder: (context, child) {
        final eased = Curves.easeInOutSine.transform(_float.value);
        return Transform.translate(offset: Offset(0,
          reduced ? 0 : (eased - .5) * 5), child: child);
      }, child: SvgPicture.asset(
        widget.offline ? 'assets/illustrations/announcement_offline.svg'
          : 'assets/illustrations/announcement_unavailable.svg',
        width: 164, height: 144, excludeFromSemantics: true)),
    ));
  }
}
