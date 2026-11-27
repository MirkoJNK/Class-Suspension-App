import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/main.dart';
import 'package:ready_to_go/src/data/profile_store.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/onboarding/soft_cloud_intro.dart';

class _MemoryProfileStore extends ProfileStore {
  _MemoryProfileStore(this.current, {this.fail = false});
  StudentProfile? current;
  final bool fail;

  @override
  Future<StudentProfile?> load() async {
    if (fail) throw StateError('Profile read unavailable');
    return current;
  }

  @override
  Future<bool> isAudioMuted() async => true;

  @override
  Future<void> setAudioMuted(bool muted) async {}

  @override
  Future<void> save(StudentProfile profile) async { current = profile; }
}

const _student = StudentProfile(
  schoolId: 'university', schoolName: 'University', campusId: 'talamban',
  campusName: 'Talamban', city: 'Cebu City', educationLevel: 'college',
  notificationsRequested: false,
  notificationPermission: NotificationPermissionState.notRequested,
);

void main() {
  testWidgets('returning student skips first-time intro', (tester) async {
    await tester.pumpWidget(ReadyToGoApp(store: _MemoryProfileStore(_student)));
    await tester.pump();
    await tester.pump();
    expect(find.byType(SoftCloudIntro), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('first-time student gets eyes-only intro', (tester) async {
    await tester.pumpWidget(ReadyToGoApp(store: _MemoryProfileStore(null)));
    await tester.pump();
    await tester.pump();
    expect(find.byType(SoftCloudIntro), findsOneWidget);
    expect(find.text('Tap to say hello'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed profile load does not pretend to be first setup',
      (tester) async {
    await tester.pumpWidget(ReadyToGoApp(
      store: _MemoryProfileStore(null, fail: true)));
    await tester.pump();
    await tester.pump();
    expect(find.byType(SoftCloudIntro), findsNothing);
    expect(find.text('Unable to read your saved settings'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
