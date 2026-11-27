import 'package:flutter/material.dart';
import '../../data/school_directory.dart';
import '../../domain/school.dart';
import '../../domain/setup_selection.dart';
import '../../domain/settings_models.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/selection_row.dart';
import '../../widgets/tactile_button.dart';

/// Full dependent form; it uses the same selection components as onboarding.
class FollowSchoolScreen extends StatefulWidget {
  const FollowSchoolScreen({super.key, required this.directory,
    required this.onSave, this.initial});
  final SchoolDirectory directory;
  final FollowedCampus? initial;
  /// Returns an error message if saving failed; null means persisted.
  final Future<String?> Function(FollowedCampus) onSave;

  @override
  State<FollowSchoolScreen> createState() => _FollowSchoolScreenState();
}

class _FollowSchoolScreenState extends State<FollowSchoolScreen> {
  final SetupSelection _selection = SetupSelection();
  final TextEditingController _search = TextEditingController();
  List<School>? _schools;
  bool _loading = true, _saving = false;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await widget.directory.load();
      if (!mounted) return;
      final old = widget.initial;
      if (old != null) {
        for (final school in list) {
          if (school.id != old.schoolId) continue;
          _selection.chooseSchool(school);
          for (final campus in school.campuses.where((c) => c.active)) {
            if (campus.id != old.campusId) continue;
            _selection.chooseCampus(campus);
            for (final level in campus.levels) {
              if (level.id == old.educationLevel) _selection.chooseLevel(level);
            }
          }
        }
      }
      setState(() { _schools = list; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _loading = false;
        _error = 'Schools are unavailable. Check your connection and try again.'; });
    }
  }

  Future<void> _save() async {
    if (!_selection.isValid || _saving) return;
    final follow = FollowedCampus.fromDirectory(
      _selection.school!, _selection.campus!, _selection.level!);
    setState(() { _saving = true; _error = null; });
    final problem = await widget.onSave(follow);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() { _saving = false; _error = problem; });
    }
  }

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final school = _selection.school;
    final campus = _selection.campus;
    final matches = (_schools ?? []).where((s) =>
      s.name.toLowerCase().contains(_search.text.trim().toLowerCase())).toList();
    return Scaffold(backgroundColor: ReadyColors.canvas,
      appBar: AppBar(backgroundColor: ReadyColors.canvas,
        surfaceTintColor: ReadyColors.canvas,
        title: Text('My schools', style: readyBody(16, weight: FontWeight.w800))),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 570),
        child: Column(children: [
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(23, 15, 23, 22),
            children: [
              Text(widget.initial == null ? 'Follow a school' : 'Change school',
                style: readyHeading(28)),
              const SizedBox(height: 7),
              Text('Choose the school, campus and level you want to follow.',
                style: readyBody(14, color: ReadyColors.secondary)),
              const SizedBox(height: 25),
              Text('School', style: readyBody(15, weight: FontWeight.w800)),
              const SizedBox(height: 9),
              TextField(controller: _search, onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: 'Search schools',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty ? null : IconButton(
                    tooltip: 'Clear search', icon: const Icon(Icons.close_rounded),
                    onPressed: () { _search.clear(); setState(() {}); }))),
              const SizedBox(height: 10),
              if (_loading) const Padding(padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator(color: ReadyColors.deepBlue))),
              if (!_loading && _schools == null) ...[
                Text('Could not load the school directory.',
                  style: readyBody(14, color: ReadyColors.secondary)),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ],
              if (!_loading && _schools != null && matches.isEmpty)
                Padding(padding: const EdgeInsets.all(16),
                  child: Text('No matching schools', style: readyBody(14,
                    color: ReadyColors.secondary))),
              if (matches.isNotEmpty) ...[
                SizedBox(height: (matches.length * 68.0).clamp(68.0, 214.0),
                  child: ListView.separated(
                    itemCount: matches.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final item = matches[index];
                      return SelectionRow(label: item.name,
                        selected: school?.id == item.id,
                        onTap: () => setState(() {
                          _selection.chooseSchool(item); _error = null;
                        }));
                    })),
              ],
              if (school != null) ...[
                const SizedBox(height: 25),
                Text('Campus', style: readyBody(15, weight: FontWeight.w800)),
                const SizedBox(height: 9),
                for (final candidate in school.campuses.where((c) => c.active)) ...[
                  SelectionRow(label: candidate.name,
                    selected: campus?.id == candidate.id,
                    onTap: () => setState(() {
                      _selection.chooseCampus(candidate); _error = null;
                    })),
                  const SizedBox(height: 7),
                ],
              ],
              if (campus != null) ...[
                const SizedBox(height: 17),
                Text('Education level', style: readyBody(15, weight: FontWeight.w800)),
                const SizedBox(height: 9),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final level in campus.levels)
                    SizedBox(width: 145, child: SelectionRow(
                      label: level.shortLabel, selected: _selection.level == level,
                      onTap: () => setState(() {
                        _selection.chooseLevel(level); _error = null;
                      }))),
                ]),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: readyBody(13, color: const Color(0xFFA32030))),
                if (_schools == null) TextButton(onPressed: _load,
                  child: const Text('Try again')),
              ],
            ])),
          Padding(padding: const EdgeInsets.fromLTRB(23, 10, 23, 16),
            child: SizedBox(width: double.infinity, child: TactileButton(
              label: widget.initial == null ? 'Follow school' : 'Save changes',
              onPressed: _selection.isValid && !_saving ? _save : null,
              busy: _saving))),
        ]))),
      ),
    );
  }
}
