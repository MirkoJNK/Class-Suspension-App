import 'dart:ui' show PointerDeviceKind;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/open_meteo_weather_repository.dart';
import '../../data/weather_preview_scenarios.dart';
import '../../domain/campus_weather_models.dart';
import '../../domain/home_models.dart';
import '../../domain/setup_selection.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/living_illustrations.dart';
import '../../widgets/soft_cloud.dart';

const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String weatherHourLabel(DateTime at, DateTime now, {bool includeDay = false}) {
  final value = manilaWallTime(at);
  final localNow = manilaWallTime(now);
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final suffix = value.hour < 12 ? 'AM' : 'PM';
  final isToday = value.year == localNow.year && value.month == localNow.month && value.day == localNow.day;
  final nextDay = DateTime.utc(localNow.year, localNow.month, localNow.day + 1);
  final isTomorrow = value.year == nextDay.year && value.month == nextDay.month && value.day == nextDay.day;
  var prefix = '';
  if (includeDay || !isToday) {
    prefix = isTomorrow ? 'Tomorrow ' : isToday ? '' :
      '${_monthNames[value.month - 1]} ${value.day}, ';
  }
  return '$prefix$hour $suffix';
}

String weatherUpdatedLabel(DateTime fetched, DateTime now) {
  final mins = math.max(0, now.difference(fetched).inMinutes);
  if (mins < 1) return 'Updated just now';
  if (mins < 60) return 'Updated $mins minute${mins == 1 ? '' : 's'} ago';
  if (mins < 24 * 60) {
    final hrs = mins ~/ 60;
    return 'Last updated $hrs hour${hrs == 1 ? '' : 's'} ago';
  }
  final value = manilaWallTime(fetched);
  return 'Last updated ${_monthNames[value.month - 1]} ${value.day}, ${value.year} at '
    '${weatherHourLabel(fetched, now)}';
}

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key, required this.profile,
    required this.controller, required this.active});
  final StudentProfile profile;
  final CampusWeatherController controller;
  final bool active;
  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  final ScrollController _scroll = ScrollController();
  final ScrollController _hoursScroll = ScrollController();
  final ValueNotifier<double> _pull = ValueNotifier(0);
  DateTime? _selectedTime;

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.ensureFresh();
      });
    }
  }

  @override
  void didUpdateWidget(covariant WeatherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _selectedTime = null;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      if (_hoursScroll.hasClients) _hoursScroll.jumpTo(0);
    }
    if (widget.active && (!oldWidget.active || !identical(oldWidget.controller, widget.controller))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.ensureFresh();
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _hoursScroll.dispose();
    _pull.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is OverscrollNotification && notification.overscroll < 0 &&
        notification.dragDetails != null) {
      _pull.value = (_pull.value - notification.overscroll).clamp(0.0, 100.0).toDouble();
    } else if (notification is ScrollEndNotification) {
      _pull.value = 0;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final reduce = readyReduceMotion(context);
    return AnimatedBuilder(animation: controller, builder: (context, _) {
      final forecast = controller.snapshot;
      final now = controller.repository.now();
      final isStale = controller.stale || controller.failed;
      final hours = forecast?.upcomingHours(now) ?? const <HourlyCampusWeather>[];
      final days = forecast?.upcomingDays(now) ?? const <DailyCampusWeather>[];
      HourlyCampusWeather? selected;
      if (hours.isNotEmpty) {
        for (final hour in hours) {
          if (hour.time == _selectedTime) { selected = hour; break; }
        }
        selected ??= hours.first;
      }
      final current = forecast?.current;
      final firstLoad = forecast == null && (controller.resolving || controller.busy);
      return RefreshIndicator(
        color: ReadyColors.deepBlue,
        backgroundColor: ReadyColors.surface,
        onRefresh: () async { await controller.refresh(manual: true); },
        child: NotificationListener<ScrollNotification>(onNotification: _onScroll,
          child: CustomScrollView(controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [SliverToBoxAdapter(child: Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(padding: const EdgeInsets.fromLTRB(22, 19, 22, 38),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ValueListenableBuilder<double>(valueListenable: _pull,
                    builder: (context, amount, child) => AnimatedSize(
                      duration: reduce ? Duration.zero : const Duration(milliseconds: 170),
                      child: amount > 8 ? SizedBox(height: 56,
                        child: Center(child: Transform.translate(
                          offset: Offset(0, math.min(amount, 80) / 14),
                          child: SoftCloud(width: 46, pauseMotion: !widget.active || reduce))))
                        : const SizedBox.shrink())),
                  Text('Weather', style: readyHeading(29)),
                  const SizedBox(height: 7),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.place_outlined, color: ReadyColors.deepBlue, size: 17),
                    const SizedBox(width: 5),
                    Expanded(child: Text('${widget.profile.campusName}, ${widget.profile.city}',
                      style: readyBody(13, color: ReadyColors.secondary,
                        weight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 14),
                  const SizedBox(height: 7),
                  if (firstLoad) ...[
                    _LoadingHero(reduce: reduce),
                    const SizedBox(height: 23),
                    _placeholderSection('Next hours', 'Preparing your hourly forecast'),
                    const SizedBox(height: 23),
                    _placeholderSection('Coming days', 'Preparing your three-day forecast'),
                  ] else if (controller.noCoordinates) ...[
                    _UnavailableHero(title: "Weather isn't available for this campus yet",
                      message: 'A verified campus location has not been configured. '
                        'Your other Ready to Go features still work normally.',
                      retry: null),
                    const SizedBox(height: 23),
                    _placeholderSection('Next hours', 'No campus forecast is configured yet'),
                    const SizedBox(height: 23),
                    _placeholderSection('Coming days', 'No campus forecast is configured yet'),
                  ] else if (forecast == null) ...[
                    _UnavailableHero(title: 'Weather is taking a little break',
                      message: "We couldn't load your campus forecast right now.",
                      retry: () => controller.refresh(manual: true)),
                    const SizedBox(height: 23),
                    _placeholderSection('Next hours', 'Hourly forecast unavailable'),
                    const SizedBox(height: 23),
                    _placeholderSection('Coming days', 'Daily forecast unavailable'),
                  ] else ...[
                    if (isStale) _FreshnessNote(
                      text: weatherUpdatedLabel(forecast.fetchedAt, now),
                      onRetry: controller.busy ? null : () => controller.refresh(manual: true)),
                    if (isStale) const SizedBox(height: 11),
                    if (current != null) _CurrentWeatherHero(current: current,
                      forecast: forecast, now: now, reduce: reduce,
                      stale: isStale, active: widget.active,
                      previewWind: controller.isPreviewMode &&
                        controller.previewScenario == WeatherPreviewScenario.windyDay)
                    else _UnavailableHero(
                      title: 'Current weather unavailable',
                      message: 'Hourly and daily forecasts may still be available below.',
                      retry: controller.busy ? null : () => controller.refresh(manual: true)),
                    const SizedBox(height: 24),
                    _sectionHeader('Next hours'),
                    const SizedBox(height: 12),
                    if (hours.isEmpty) _SectionUnavailable(
                      text: 'Hourly forecast unavailable',
                      detail: 'There are no verified upcoming hours to display.')
                    else ...[
                      SizedBox(height: MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 215 : 141,
                        child: ScrollConfiguration(behavior: const _WeatherScrollBehavior(),
                          child: ListView.separated(controller: _hoursScroll,
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.only(right: 5),
                            itemCount: hours.length,
                            separatorBuilder: (context, i) => const SizedBox(width: 9),
                            itemBuilder: (context, i) {
                              final hour = hours[i];
                              return _HourCard(hour: hour, now: now,
                                selected: selected!.time == hour.time,
                                reduce: reduce, onTap: () {
                                  if (_selectedTime == hour.time) return;
                                  setState(() => _selectedTime = hour.time);
                                });
                            }))),
                      const SizedBox(height: 11),
                      AnimatedSwitcher(duration: reduce ? Duration.zero :
                        const Duration(milliseconds: 210),
                        switchInCurve: Curves.easeOutCubic,
                        child: _HourlyDetails(key: ValueKey(selected!.time),
                          forecast: selected!, now: now)),
                    ],
                    const SizedBox(height: 25),
                    _sectionHeader('Coming days'),
                    const SizedBox(height: 12),
                    if (days.isEmpty) const _SectionUnavailable(
                      text: 'Daily forecast unavailable',
                      detail: 'The coming days could not be confirmed.')
                    else _DaysPanel(days: days, now: now),
                    const SizedBox(height: 20),
                    if (controller.busy) Row(children: [
                      const Icon(Icons.sync_rounded, color: ReadyColors.secondary, size: 15),
                      const SizedBox(width: 5),
                      Text('Checking for updated weather…',
                        style: readyBody(11.5, color: ReadyColors.secondary)),
                    ]),
                  ],
                ]))),))],
          )),
      );
    });
  }

  Widget _sectionHeader(String name) => Text(name, style: readyHeading(20));

  Widget _placeholderSection(String name, String message) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(name, style: readyHeading(20)),
      const SizedBox(height: 12),
      Container(padding: const EdgeInsets.all(19),
        decoration: BoxDecoration(color: ReadyColors.surface,
          border: Border.all(color: ReadyColors.edge), borderRadius: BorderRadius.circular(18)),
        child: Text(message, style: readyBody(13.5,
          color: ReadyColors.secondary))),
    ]);
}

/// Clearly labelled development-only test controls. The live app has no
/// scenario switcher and no simulated values. This panel never fetches an API.
class _WeatherScrollBehavior extends MaterialScrollBehavior {
  const _WeatherScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad,
  };
}

class _CurrentWeatherHero extends StatelessWidget {
  const _CurrentWeatherHero({required this.current, required this.forecast,
    required this.now, required this.stale, required this.reduce, required this.active,
    this.previewWind = false});
  final CurrentCampusWeather current;
  final CampusWeatherSnapshot forecast;
  final DateTime now;
  final bool stale, reduce, active, previewWind;

  Color get tint {
    final condition = previewWind ? WeatherCondition.windy : current.art;
    if (!current.isDay) return isWetWeather(current.code)
        ? const Color(0xFFDDE3F2) : const Color(0xFFE5E1F4);
    return switch (condition) {
      WeatherCondition.sunny || WeatherCondition.partlyCloudy => const Color(0xFFFFF0D7),
      WeatherCondition.rainy || WeatherCondition.heavyRain || WeatherCondition.storm => const Color(0xFFD9EAFB),
      WeatherCondition.cloudy || WeatherCondition.windy => const Color(0xFFE5EAF1),
      _ => ReadyColors.selected,
    };
  }

  @override
  Widget build(BuildContext context) {
    final local = manilaWallTime(current.validAt);
    final hour = DateTime.utc(local.year, local.month, local.day, local.hour).subtract(manilaOffset);
    HourlyCampusWeather? matching;
    for (final point in forecast.hourly) {
      if (point.time == hour) { matching = point; break; }
    }
    final rain = matching?.rainChance;
    return AnimatedContainer(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 520),
      curve: Curves.easeInOutCubic,
      decoration: BoxDecoration(color: tint,
        borderRadius: BorderRadius.circular(24)),
      padding: const EdgeInsets.fromLTRB(19, 19, 19, 17),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(stale ? 'Last-known weather' : 'Current weather',
              style: readyBody(12.2, color: ReadyColors.secondary,
                weight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('${current.temperature.round()}°C', style: readyHeading(37)),
            const SizedBox(height: 3),
            Text(current.description, style: readyBody(15.2,
              weight: FontWeight.w900)),
            if (current.feelsLike != null) ...[
              const SizedBox(height: 5),
              Text('Feels like ${current.feelsLike!.round()}°C',
                style: readyBody(12.5, color: ReadyColors.secondary)),
            ],
          ])),
          const SizedBox(width: 4),
          TickerMode(enabled: active && !reduce,
            child: AnimatedSwitcher(duration: reduce ? Duration.zero :
              const Duration(milliseconds: 470),
              child: LivingWeatherScene(
                key: ValueKey('${previewWind ? WeatherCondition.windy.name : current.art.name}-${current.isDay}'),
                condition: previewWind ? WeatherCondition.windy : current.art,
                night: !current.isDay,
                size: MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 76 :
                  MediaQuery.sizeOf(context).width < 360 ? 100 : 132))),
        ]),
        const SizedBox(height: 14),
        Container(height: 1, color: const Color(0xFFC7D7E9)),
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 8, children: [
          if (rain != null) _Fact(icon: Icons.water_drop_outlined,
            label: 'Rain chance this hour ${rain.round()}%'),
          if (current.windSpeed != null) _Fact(icon: Icons.air_rounded,
            label: 'Wind ${current.windSpeed!.round()} km/h'),
        ]),
      ]),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: ReadyColors.deepBlue, size: 16),
    const SizedBox(width: 5),
    Flexible(child: Text(label, style: readyBody(12.2,
      color: ReadyColors.ink, weight: FontWeight.w700))),
  ]);
}

class _HourCard extends StatelessWidget {
  const _HourCard({required this.hour, required this.now,
    required this.selected, required this.reduce, required this.onTap});
  final HourlyCampusWeather hour;
  final DateTime now;
  final bool selected, reduce;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final localHour = manilaWallTime(hour.time);
    final localNow = manilaWallTime(now);
    final currentBucket = localHour.year == localNow.year && localHour.month == localNow.month &&
      localHour.day == localNow.day && localHour.hour == localNow.hour;
    final label = currentBucket ? 'Now' : weatherHourLabel(hour.time, now);
    final small = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final temperatureLabel = hour.temperature == null ? 'Temperature unavailable' :
      '${hour.temperature!.round()} degrees Celsius';
    final rainLabel = hour.rainChance == null ? 'Rain chance unavailable' :
      '${hour.rainChance!.round()} percent chance of rain';
    return Semantics(button: true, selected: selected,
      label: '$label forecast. $temperatureLabel. $rainLabel',
      child: InkWell(borderRadius: BorderRadius.circular(17), onTap: onTap,
        child: AnimatedContainer(duration: reduce ? Duration.zero :
          const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: small ? 93 : 84,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
          decoration: BoxDecoration(color: selected ? ReadyColors.selected : ReadyColors.surface,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: selected ? ReadyColors.blue : ReadyColors.edge,
              width: selected ? 1.8 : 1)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, maxLines: 2, textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: readyBody(11.8, weight: FontWeight.w900,
                color: selected ? ReadyColors.deepBlue : ReadyColors.secondary)),
            const SizedBox(height: 4),
            _WeatherStaticArt(code: hour.code, size: 40,
              isNight: localHour.hour < 6 || localHour.hour >= 19),
            const SizedBox(height: 4),
            Text(hour.temperature == null ? '—' : '${hour.temperature!.round()}°',
              style: readyHeading(18)),
            if (hour.rainChance != null) Row(mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.water_drop_outlined,
                  color: ReadyColors.blue, size: 13),
                Text('${hour.rainChance!.round()}%',
                  style: readyBody(11.1, color: ReadyColors.secondary,
                    weight: FontWeight.w800)),
              ]),
          ])),
      ));
  }
}

class _HourlyDetails extends StatelessWidget {
  const _HourlyDetails({super.key, required this.forecast, required this.now});
  final HourlyCampusWeather forecast;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final local = manilaWallTime(forecast.time);
    final label = '${weatherHourLabel(forecast.time, now, includeDay: true)}, '
      '${_monthNames[local.month - 1]} ${local.day}';
    return Container(padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF1F6FF),
        borderRadius: BorderRadius.circular(17)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: readyBody(13.2, weight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text(forecast.description, style: readyBody(12.5,
          color: ReadyColors.secondary, weight: FontWeight.w700)),
        const SizedBox(height: 9),
        Wrap(spacing: 13, runSpacing: 8, children: [
          if (forecast.temperature != null) _Fact(icon: Icons.thermostat_outlined,
            label: '${forecast.temperature!.round()}°C'),
          if (forecast.rainChance != null) _Fact(icon: Icons.water_drop_outlined,
            label: 'Rain ${forecast.rainChance!.round()}%'),
          if (forecast.windSpeed != null) _Fact(icon: Icons.air_rounded,
            label: 'Wind ${forecast.windSpeed!.round()} km/h'),
        ]),
      ]));
  }
}

class _DaysPanel extends StatelessWidget {
  const _DaysPanel({required this.days, required this.now});
  final List<DailyCampusWeather> days;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final localNow = manilaWallTime(now);
    final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
    final compact = MediaQuery.sizeOf(context).width < 360 ||
      MediaQuery.textScalerOf(context).scale(1) > 1.4;
    Widget dayLabel(DailyCampusWeather day) => Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(day.day == today ? 'Today' :
          day.day == today.add(const Duration(days: 1)) ? 'Tomorrow' :
          '${_monthNames[day.day.month - 1]} ${day.day.day}',
          style: readyBody(12.7, weight: FontWeight.w900)),
        Text('${_monthNames[day.day.month - 1]} ${day.day.day}',
          style: readyBody(10.8, color: ReadyColors.secondary)),
      ]);
    Widget temperatures(DailyCampusWeather day) => Row(mainAxisSize: MainAxisSize.min,
      children: [
        Text(day.high == null ? '—' : '${day.high!.round()}°',
          style: readyBody(12.5, weight: FontWeight.w900)),
        const SizedBox(width: 5),
        Text(day.low == null ? '—' : '${day.low!.round()}°',
          style: readyBody(11.5, color: ReadyColors.secondary)),
      ]);
    return Container(decoration: BoxDecoration(color: ReadyColors.surface,
      border: Border.all(color: ReadyColors.edge), borderRadius: BorderRadius.circular(19)),
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Column(children: [
        for (var index = 0; index < days.length; index++) ...[
          if (index > 0) const Divider(height: 1, thickness: 1, color: ReadyColors.edge),
          Padding(padding: const EdgeInsets.symmetric(vertical: 12),
            child: compact ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: dayLabel(days[index])),
                temperatures(days[index])]),
              const SizedBox(height: 8),
              Row(children: [
                _WeatherStaticArt(code: days[index].code, size: 36),
                const SizedBox(width: 9),
                Expanded(child: Text(days[index].description,
                  style: readyBody(11.8, color: ReadyColors.secondary,
                    weight: FontWeight.w700))),
              ]),
            ]) : Row(children: [
              SizedBox(width: 87, child: dayLabel(days[index])),
              _WeatherStaticArt(code: days[index].code, size: 39),
              const SizedBox(width: 6),
              Expanded(child: Text(days[index].description, maxLines: 2,
                style: readyBody(11.5, color: ReadyColors.secondary,
                  weight: FontWeight.w700))),
              const SizedBox(width: 7),
              temperatures(days[index]),
            ])),
        ],
      ]));
  }
}

/// Exact compact artwork for forecast cards/rows. Unlike the large animated
/// hero, these are single, pre-composed day/night silhouettes: the foreground
/// cloud occludes the sun/moon and cannot expose stray rays through its edge.
/// Both Next hours and Coming days use this same mapping.
String weatherStaticAssetFor(int? code, {required bool isNight}) {
  final art = weatherArt(code, isDay: !isNight);
  return switch (art) {
    WeatherCondition.sunny => 'weather_sun.svg',
    WeatherCondition.nightClear => 'weather_moon.svg',
    WeatherCondition.partlyCloudy => isNight
      ? 'weather_partly_night_compact.svg'
      : 'weather_partly_day_compact.svg',
    WeatherCondition.windy => 'weather_wind.svg',
    _ => 'weather_cloud.svg',
  };
}

class _WeatherStaticArt extends StatelessWidget {
  const _WeatherStaticArt({required this.code, required this.size, this.isNight = false});
  final int? code;
  final double size;
  final bool isNight;
  @override
  Widget build(BuildContext context) {
    final art = weatherArt(code, isDay: !isNight);
    final file = weatherStaticAssetFor(code, isNight: isNight);
    final rain = art == WeatherCondition.rainy || art == WeatherCondition.heavyRain;
    final storm = art == WeatherCondition.storm;
    Widget svg(String path) => SvgPicture.asset('assets/illustrations/$path',
      fit: BoxFit.contain, excludeFromSemantics: true);
    return Semantics(image: true, label: weatherDescription(code, isDay: !isNight),
      child: SizedBox(width: size, height: size * .875,
        child: Stack(children: [
          // Partly-cloudy art already includes the correct sky body, so never
          // add a second sun or moon underneath that artwork.
          if (isNight && art != WeatherCondition.nightClear &&
              art != WeatherCondition.partlyCloudy)
            Positioned.fill(child: svg('weather_moon.svg')),
          if (rain) Positioned.fill(child: CustomPaint(painter: _SmallRainPainter())),
          if (storm) Positioned.fill(child: svg('weather_storm.svg')),
          Positioned.fill(child: svg(file)),
        ])));
  }
}

class _FreshnessNote extends StatelessWidget {
  const _FreshnessNote({required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(color: const Color(0xFFE8EFF9),
      borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      const Icon(Icons.info_outline_rounded, color: ReadyColors.deepBlue, size: 19),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: readyBody(11.8, color: ReadyColors.deepBlue,
        weight: FontWeight.w800))),
      if (onRetry != null) TextButton(onPressed: onRetry,
        child: Text('Retry', style: readyBody(12, weight: FontWeight.w900,
          color: ReadyColors.deepBlue))),
    ]));
}

class _LoadingHero extends StatelessWidget {
  const _LoadingHero({required this.reduce});
  final bool reduce;
  @override
  Widget build(BuildContext context) => Container(
    height: 208, padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(color: ReadyColors.selected,
      borderRadius: BorderRadius.circular(24)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Skeleton(width: 88, height: 11), const SizedBox(height: 16),
            _Skeleton(width: 95, height: 36), const SizedBox(height: 13),
            _Skeleton(width: 125, height: 13),
          ])),
        TickerMode(enabled: !reduce,
          child: const LivingWeatherScene(condition: WeatherCondition.unknown, size: 103)),
      ]),
      const Spacer(),
      Text('Getting your campus forecast...',
        style: readyBody(12.8, color: ReadyColors.deepBlue,
          weight: FontWeight.w800)),
    ]));
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.width, required this.height});
  final double width, height;
  @override
  Widget build(BuildContext context) => Container(width: width, height: height,
    decoration: BoxDecoration(color: const Color(0xFFCBDCF6),
      borderRadius: BorderRadius.circular(9)));
}

class _UnavailableHero extends StatelessWidget {
  const _UnavailableHero({required this.title, required this.message, this.retry});
  final String title, message;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: ReadyColors.selected,
      borderRadius: BorderRadius.circular(24)),
    padding: const EdgeInsets.fromLTRB(18, 21, 18, 23),
    child: Column(children: [
      const LivingWeatherScene(condition: WeatherCondition.unknown, size: 111),
      const SizedBox(height: 8),
      Text(title, textAlign: TextAlign.center, style: readyHeading(20)),
      const SizedBox(height: 8),
      Text(message, textAlign: TextAlign.center,
        style: readyBody(12.8, color: ReadyColors.secondary)),
      if (retry != null) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: retry,
          style: OutlinedButton.styleFrom(backgroundColor: ReadyColors.surface,
            foregroundColor: ReadyColors.deepBlue,
            side: const BorderSide(color: ReadyColors.edge),
            minimumSize: const Size(132, 45)),
          icon: const Icon(Icons.refresh_rounded, size: 19),
          label: Text('Try again', style: readyBody(13.5,
            weight: FontWeight.w900, color: ReadyColors.deepBlue))),
      ],
    ]));
}

class _SectionUnavailable extends StatelessWidget {
  const _SectionUnavailable({required this.text, required this.detail});
  final String text, detail;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(color: ReadyColors.surface,
      borderRadius: BorderRadius.circular(17), border: Border.all(color: ReadyColors.edge)),
    child: Row(children: [
      const Icon(Icons.cloud_outlined, color: ReadyColors.deepBlue, size: 24),
      const SizedBox(width: 11),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: readyBody(13.5, weight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(detail, style: readyBody(12, color: ReadyColors.secondary)),
      ])),
    ]));
}

/// Three original-style blue rain strokes, under the cloud, for compact icons.
class _SmallRainPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF3678F5)
      ..strokeWidth = math.max(1.3, size.width * .042)
      ..strokeCap = StrokeCap.round;
    for (final ratio in [0.35, 0.53, 0.70]) {
      final x = size.width * ratio;
      canvas.drawLine(Offset(x, size.height * .79),
        Offset(x - size.width * .045, size.height * .94), paint);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
