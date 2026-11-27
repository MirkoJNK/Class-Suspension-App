import 'package:flutter/material.dart';
import '../../data/compact_preview.dart';
import '../../data/home_preview_data.dart';
import '../../data/weather_preview_scenarios.dart';
import '../../domain/home_models.dart';
import '../../domain/school.dart';
import '../../domain/settings_models.dart';
import '../../domain/setup_selection.dart';
import '../../theme/ready_theme.dart';
import 'preview_journeys.dart';

enum AppPreset { suspension, timeline, connection, empty, setup }
const appPresetLabels = ['Suspension & targeting', 'Announcements & timing',
  'Connection & recovery', 'No announcements', 'Onboarding & settings'];
const weatherPresetLabels = ['Conditions', 'Forecast', 'Campus weather', 'Availability'];

class PreviewControls {
  PreviewControls({this.targetId, this.lgu=true, this.partial=false, this.allCampuses=false,
    this.level='basic', this.sector='both', this.cityId, Set<String>? selectedLevels,
    DateTime? start, DateTime? end, this.connection=HomePreviewScenario.retryRecovery})
    : selectedLevels=Set.unmodifiable(selectedLevels ?? {'jhs'}),
      start=start ?? previewAt(8), end=end ?? previewAt(12);
  final String? targetId, cityId;
  final bool lgu, partial, allCampuses;
  final String level, sector;
  final Set<String> selectedLevels;
  final DateTime start, end;
  final HomePreviewScenario connection;
}

class CompactAppPreviewPage extends StatefulWidget {
  const CompactAppPreviewPage({super.key, required this.profiles, required this.active,
    required this.clock, required this.controls, required this.existingRecords, required this.onApply});
  final List<StudentProfile> profiles;
  final AppPreset active;
  final DateTime clock;
  final PreviewControls controls;
  final List<HomeNotice> existingRecords;
  final Future<void> Function(AppPreset, HomePreviewScenario, List<HomeNotice>,
      DateTime, PreviewControls) onApply;
  @override State<CompactAppPreviewPage> createState() => _CompactAppPreviewPageState();
}
class _CompactAppPreviewPageState extends State<CompactAppPreviewPage> {
  late AppPreset _preset = widget.active;
  late int _target = widget.profiles.isEmpty ? 0 : widget.profiles.indexWhere((p)=>FollowedCampus.fromProfile(p).id==widget.controls.targetId).clamp(0,
      widget.profiles.length-1).toInt();
  late bool _lgu = widget.controls.lgu, _partial = widget.controls.partial,
      _allCampuses = widget.controls.allCampuses;
  late String _level = widget.controls.level, _sector = widget.controls.sector;
  late String? _cityId = widget.controls.cityId;
  // Explicit reference geography from the bundled dashboard fixture, not
  // inferred from school names. Additional followed cities are data-driven.
  Map<String, String> get _cities => {
    '0730600000':'Cebu City', '0731300000':'Mandaue City',
    for(final p in widget.profiles) if(p.jurisdictionId!=null) p.jurisdictionId!:p.city,
  };
  String get _selectedCity => _cities.containsKey(_cityId) ? _cityId! :
    widget.profiles.isNotEmpty && _cities.containsKey(widget.profiles[_target].jurisdictionId)
      ? widget.profiles[_target].jurisdictionId! : _cities.keys.first;
  late final Set<String> _selectedLevels = {...widget.controls.selectedLevels};
  late HomePreviewScenario _connection = widget.controls.connection;
  late DateTime _clock = widget.clock;
  late DateTime _start = widget.controls.start, _end = widget.controls.end;
  bool _busy = false;
  String? _error;

  Widget _choice<T>(String label, T value, List<DropdownMenuItem<T>> items, ValueChanged<T?> change) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: DropdownButtonFormField<T>(
      key: ValueKey('preview-field-$label'), value: value, isExpanded: true, decoration: InputDecoration(labelText: label), items: items, onChanged: change));
  DropdownMenuItem<String> _item(String value, String label) => DropdownMenuItem(value: value,
      child: Text(label));
  String _stamp(DateTime date) => date.toUtc().add(const Duration(hours: 8)).toIso8601String().substring(0,
      16).replaceFirst('T', ' ');
  Future<void> _pick(DateTime date, ValueChanged<DateTime> change, {bool dateOnly=false}) async {
    final local = date.toUtc().add(const Duration(hours: 8));
    final day = await showDatePicker(context: context, initialDate: DateTime(local.year,
        local.month, local.day),
      firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (!mounted || day == null) return;
    if (dateOnly) {
      setState(() => change(DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 8))));
      return;
    }
    final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: local.hour,
        minute: local.minute));
    if (!mounted || time == null) return;
    setState(() => change(DateTime.utc(day.year, day.month, day.day, time.hour,
        time.minute).subtract(const Duration(hours: 8))));
  }
  Widget _date(String label, DateTime date, ValueChanged<DateTime> change,
      {bool dateOnly=false}) => ListTile(
    contentPadding: EdgeInsets.zero, title: Text(label), subtitle: Text(dateOnly?_stamp(date).substring(0,
        10):_stamp(date)),
    trailing: const Icon(Icons.edit_calendar_outlined), onTap: () => _pick(date,
        change, dateOnly: dateOnly));
  Future<void> _apply() async {
    if (_busy) return;
    if (_preset == AppPreset.setup) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PreviewJourneyPicker()));
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final target = previewDirectoryProfile(widget.profiles[_target]);
      final levels = _level == 'all' ? previewAllLevels : _level == 'basic' ? previewBasicLevels :
        _level == 'selected' ? _selectedLevels.toList() : [_level];
      if (_preset == AppPreset.suspension && levels.isEmpty) {
        throw StateError('Choose a valid audience.');
      }
      if (_preset == AppPreset.suspension && _partial && !_end.isAfter(_start)) {
        throw StateError('End must be after start.');
      }
      final audience = PreviewAudience(target: target, lgu: _preset == AppPreset.suspension && _lgu,
        levels: _preset == AppPreset.suspension ? levels : previewAllLevels,
        sectors: _sector == 'both' ? previewBothSectors : [SchoolSector.values.firstWhere((s) => s.name == _sector)],
        allCampuses: _preset == AppPreset.suspension && _allCampuses,
        lguJurisdiction: _selectedCity, lguCity: _cities[_selectedCity]);
      final midnight = manilaCalendarDate(_start).subtract(const Duration(hours: 8));
      final records = switch (_preset) {
        AppPreset.suspension => [audience.notice('configured-suspension',
          _partial ? AnnouncementType.partialSuspension : AnnouncementType.classSuspension,
          midnight.subtract(const Duration(days: 1)), start: _partial ? _start : midnight,
              end: _partial ? _end : midnight.add(const Duration(days: 1)))],
        AppPreset.timeline => previewTimeline(audience),
        AppPreset.connection => widget.existingRecords,
        _ => <HomeNotice>[],
      };
      await widget.onApply(_preset, _preset == AppPreset.connection ? _connection : HomePreviewScenario.ongoing,
          records, _clock, PreviewControls(targetId: FollowedCampus.fromProfile(target).id,
          lgu: _lgu, partial: _partial,
          allCampuses: _allCampuses, level: _level, sector: _sector, selectedLevels: _selectedLevels,
          start: _start, end: _end, connection: _connection, cityId: _selectedCity));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() { _error = e is StateError ? e.message.toString() : 'Could not apply fixture.'; });
    } finally { if (mounted) setState(() => _busy = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: ReadyColors.canvas,
    appBar: AppBar(backgroundColor: ReadyColors.canvas, title: Text('App scenarios',
        style: readyHeading(23))),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
      for (final p in AppPreset.values) ListTile(contentPadding: EdgeInsets.zero,
        title: Text(appPresetLabels[p.index], style: readyBody(15, weight: FontWeight.w700)),
        trailing: p == _preset ? const Icon(Icons.check, color: ReadyColors.deepBlue) : null,
        onTap: _busy ? null : () => setState(() { _preset=p; _error=null; })),
      const Divider(), const SizedBox(height: 12),
      if (widget.profiles.isNotEmpty && ((_preset == AppPreset.suspension && !_lgu) || _preset == AppPreset.timeline))
        _choice<int>('Target', _target, [for(int i=0;i<widget.profiles.length;i++) DropdownMenuItem(value: i,
          child:Text('${widget.profiles[i].schoolName} — ${widget.profiles[i].campusName}, ${EducationLevel.parse(widget.profiles[i].educationLevel).accessibleLabel}',overflow:TextOverflow.ellipsis))],
          (v) => setState(() => _target=v!)),
      if (_preset == AppPreset.suspension) ...[
        _choice<String>('Type', _partial?'partial':'full', [_item('full',
            'Class suspension'), _item('partial', 'Partial class suspension')],
            (v)=>setState(()=>_partial=v=='partial')),
        _choice<String>('Issuer', _lgu?'lgu':'school', [_item('school',
            'School'), _item('lgu', 'LGU')], (v)=>setState(()=>_lgu=v=='lgu')),
        if (_lgu) ...[
          _choice<String>('Municipality', _selectedCity, [for(final city in _cities.entries) _item(city.key,
              city.value)], (v)=>setState(()=>_cityId=v)),
          _choice<String>('Sector', _sector, [_item('both', 'Both'), _item('public',
              'Public'), _item('private', 'Private')], (v)=>setState(()=>_sector=v!)),
        ]
        else SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('All campuses'),
            value: _allCampuses, onChanged: (v)=>setState(()=>_allCampuses=v)),
        _choice<String>('Education level', _level, [_item('all', 'All levels'),
            _item('basic', 'Basic Education'), _item('selected', 'Selected levels'),
          for(final l in EducationLevel.values) _item(l.id, l.accessibleLabel)],
              (v)=>setState(()=>_level=v!)),
        if (_level=='selected') Wrap(spacing: 6, children: [for(final l in EducationLevel.values) FilterChip(label: Text(l.accessibleLabel),
            selected: _selectedLevels.contains(l.id), onSelected: (v)=>setState(() { if(v) {_selectedLevels.add(l.id);} else {_selectedLevels.remove(l.id);} }))]),
        _date(_partial?'Effective from (PHT)':'Effective date (PHT)', _start,
            (v)=>_start=v, dateOnly: !_partial),
        if(_partial) _date('Effective until (PHT)', _end, (v)=>_end=v),
      ],
      if(_preset==AppPreset.connection) _choice<HomePreviewScenario>('Response', _connection, [
        for(final s in [HomePreviewScenario.retryRecovery, HomePreviewScenario.slowLoading,
            HomePreviewScenario.offlineCached, HomePreviewScenario.totalFailure,
            HomePreviewScenario.statusOnly]) DropdownMenuItem(value: s,
            child: Text(switch(s){HomePreviewScenario.retryRecovery=>'Retry recovery',
            HomePreviewScenario.slowLoading=>'Delayed', HomePreviewScenario.offlineCached=>'Offline (cached)',
            HomePreviewScenario.totalFailure=>'Unavailable', HomePreviewScenario.statusOnly=>'Announcements fail',
            _=>s.displayName}, overflow: TextOverflow.ellipsis))], (v)=>setState(()=>_connection=v!)),
      if(_preset!=AppPreset.setup) _date('Test clock (PHT)', _clock, (v)=>_clock=v),
      if(_error!=null) Text(_error!, style: readyBody(13, color: Colors.red.shade800)),
      const SizedBox(height: 12), FilledButton(onPressed: _busy||widget.profiles.isEmpty?null:_apply,
          child: Text(_preset==AppPreset.setup?'Open setup':'Apply scenario')),
    ])));
}

class CompactWeatherPreviewPage extends StatefulWidget {
  const CompactWeatherPreviewPage({super.key, required this.active, required this.onApply});
  final WeatherPreviewScenario active;
  final ValueChanged<WeatherPreviewScenario> onApply;
  @override State<CompactWeatherPreviewPage> createState()=>_CompactWeatherPreviewPageState();
}
class _CompactWeatherPreviewPageState extends State<CompactWeatherPreviewPage> {
  late WeatherPreviewScenario _scene=widget.active;
  late int _group=_groupOf(_scene);
  static int _groupOf(WeatherPreviewScenario s)=>s==WeatherPreviewScenario.differentCampuses?2:s.group==WeatherPreviewGroup.forecast?1:s.group==WeatherPreviewGroup.availability?3:0;
  late bool _night=widget.active.isNight;
  List<WeatherPreviewScenario> get _choices=>switch(_group){
    0=>WeatherPreviewScenario.values.where((s)=>s.group==(_night?WeatherPreviewGroup.night: WeatherPreviewGroup.day)).toList(),
    1=>[WeatherPreviewScenario.changingForecast, WeatherPreviewScenario.dayNightTransition,
        WeatherPreviewScenario.missingMeasurements],
    2=>[WeatherPreviewScenario.differentCampuses],
    _=>[WeatherPreviewScenario.delayed, WeatherPreviewScenario.offlineWithCache,
        WeatherPreviewScenario.apiUnavailable, WeatherPreviewScenario.partialNoHourly,
        WeatherPreviewScenario.partialNoCurrent, WeatherPreviewScenario.partialNoDaily,
        WeatherPreviewScenario.invalidPayload],
  };
  @override Widget build(BuildContext context){
    final choices=_choices;
    final selected=choices.contains(_scene)?_scene: choices.first;
    return Scaffold(backgroundColor: ReadyColors.canvas, appBar: AppBar(backgroundColor: ReadyColors.canvas,
        title: Text('Weather scenarios', style: readyHeading(23))),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
        for(int i=0;i<weatherPresetLabels.length;i++) ListTile(contentPadding: EdgeInsets.zero,
            title: Text(weatherPresetLabels[i], style: readyBody(15, weight: FontWeight.w700)),
            trailing: _group==i?const Icon(Icons.check, color: ReadyColors.deepBlue):null,
            onTap: ()=>setState(()=>_group=i)),
        const Divider(), const SizedBox(height: 12),
        if(_group==0) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Night'),
            value: _night, onChanged: (v)=>setState(()=>_night=v)),
        if(choices.length>1) DropdownButtonFormField<WeatherPreviewScenario>(key:ValueKey('weather-$_group-$_night'),value:selected,isExpanded:true,decoration:const InputDecoration(labelText:'Condition'),items:[for(final s in choices) DropdownMenuItem(value:s,child:Text(s.label,overflow:TextOverflow.ellipsis))],onChanged:(s)=>setState(()=>_scene=s!)),
        const SizedBox(height: 16), FilledButton(onPressed: (){widget.onApply(selected);Navigator.of(context).pop();},
            child: const Text('Apply scenario')),
      ])));
  }
}
