import 'package:flutter/material.dart';
import '../../domain/settings_models.dart';
import '../../domain/school.dart';
import '../../data/preview_school_catalog.dart';
import '../../config/preview_mode.dart';
import '../../theme/ready_theme.dart';
import '../../widgets/tactile_button.dart';

class ManageSchoolScreen extends StatefulWidget {
  const ManageSchoolScreen({super.key, required this.follow,
    required this.isViewing, required this.onView,
    required this.onEdit, required this.onUnfollow});
  final FollowedCampus follow;
  final bool isViewing;
  final Future<String?> Function() onView;
  final Future<bool> Function() onEdit;
  final Future<String?> Function() onUnfollow;

  @override
  State<ManageSchoolScreen> createState() => _ManageSchoolScreenState();
}

class _ManageSchoolScreenState extends State<ManageSchoolScreen> {
  bool _busy = false;
  String? _error;
  Future<void> _view() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    final message = await widget.onView();
    if (!mounted) return;
    if (message == null) Navigator.pop(context);
    else setState(() { _busy = false; _error = message; });
  }

  Future<void> _edit() async {
    if (_busy) return;
    final done = await widget.onEdit();
    if (done && mounted) Navigator.of(context).pop();
  }

  Future<void> _unfollow() async {
    if (_busy) return;
    final shouldRemove = await showDialog<bool>(context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Unfollow school?', style: readyHeading(23)),
        content: Text('Remove ${widget.follow.schoolName}, '
          '${widget.follow.campusName} (${EducationLevel.parse(widget.follow.educationLevel).shortLabel}) '
          'from your followed schools?', style: readyBody(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Unfollow', style: TextStyle(color: Color(0xFFA32030)))),
        ],
      ));
    if (shouldRemove != true || !mounted) return;
    setState(() { _busy = true; _error = null; });
    final result = await widget.onUnfollow();
    if (!mounted) return;
    if (result == null) Navigator.of(context).pop();
    else setState(() { _busy = false; _error = result; });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ReadyColors.canvas,
    appBar: AppBar(title: Text('My schools', style: readyBody(16,
      weight: FontWeight.w800)), backgroundColor: ReadyColors.canvas,
      surfaceTintColor: ReadyColors.canvas),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 570),
      child: ListView(padding: const EdgeInsets.fromLTRB(23, 24, 23, 24),
        children: [
          Text('Manage school', style: readyHeading(29)),
          const SizedBox(height: 18),
          Text(widget.follow.schoolName, style: readyBody(17, weight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('${widget.follow.campusName}\n'
            '${EducationLevel.parse(widget.follow.educationLevel).accessibleLabel}\n'
            '${widget.follow.city}',
            style: readyBody(14, color: ReadyColors.secondary)),
          const SizedBox(height: 24),
          if (previewSchoolsEnabled &&
              PreviewSchoolCatalog.isKnownFixtureSchool(widget.follow.schoolId) &&
              !PreviewSchoolCatalog.isSelectable(widget.follow.schoolId,
                widget.follow.campusId, widget.follow.educationLevel)) ...[
            Text('This campus or level is no longer offered in the preview. '
              'Choose a current campus or level to continue.',
              style: readyBody(13, color: const Color(0xFFA32030))),
            const SizedBox(height: 14),
          ],
          if (widget.isViewing) Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: ReadyColors.selected,
              borderRadius: BorderRadius.circular(15)),
            child: Text('Currently viewing on Home', style: readyBody(14,
              color: ReadyColors.deepBlue, weight: FontWeight.w800)))
          else SizedBox(height: 54, child: OutlinedButton.icon(
            onPressed: _busy ? null : _view,
            icon: const Icon(Icons.home_outlined, size: 21),
            label: const Text('View on Home'))),
          const SizedBox(height: 17),
          TactileButton(label: 'Change campus or level',
            onPressed: _busy ? null : _edit, busy: _busy),
          const SizedBox(height: 20),
          TextButton(onPressed: _busy ? null : _unfollow,
            child: Text('Unfollow school', style: readyBody(14,
              color: const Color(0xFFA32030), weight: FontWeight.w800))),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: readyBody(13, color: const Color(0xFFA32030)))),
        ]),
    ))),
  );
}
