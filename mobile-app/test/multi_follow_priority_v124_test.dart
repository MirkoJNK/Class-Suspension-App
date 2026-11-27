import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/compact_preview.dart';
import 'package:ready_to_go/src/data/home_preview_data.dart';
import 'package:ready_to_go/src/data/preview_school_catalog.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/domain/settings_models.dart';
import 'package:ready_to_go/src/domain/setup_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_effective_selection.dart';

StudentProfile profile(String schoolId, String campusId, EducationLevel level) {
  final school = PreviewSchoolCatalog.schools.firstWhere((s) => s.id == schoolId);
  final campus = school.campuses.firstWhere((c) => c.id == campusId);
  return (SetupSelection()..chooseSchool(school)..chooseCampus(campus)..chooseLevel(level))
    .commit(notificationPermission: NotificationPermissionState.notRequested);
}

void main() {
  final usc = profile('usc-preview', 'usc-talamban', EducationLevel.college);
  final high = profile('preview-ccnshs', 'preview-ccnshs-main', EducationLevel.juniorHigh);
  final highSenior = profile('preview-ccnshs', 'preview-ccnshs-main', EducationLevel.seniorHigh);
  final follows = [usc, high, highSenior].map(FollowedCampus.fromProfile).toList();
  final at = previewAt(10);
  List<String> ids(List<FollowedCampus> list) => list.map((f)=>f.id).toList();
  PreviewAudience audience(List<String> levels) => PreviewAudience(target: high, lgu: true,
    levels: levels, sectors: previewBothSectors);
  HomeNotice notice(List<String> levels) => audience(levels).notice('fixed',
      AnnouncementType.classSuspension,
    previewAt(-1), start: previewAt(0), end: previewAt(24));
  Map<String, HomeStatus> statuses(List<HomeNotice> records) => {for(final p in [usc, high, highSenior])
    FollowedCampus.fromProfile(p).id: resolvePreviewStatus(records, p, at)};

  test('JHS-only, Basic Education, all and none are stable partitions, not filters', () {
    final original=ids(follows);
    final jhs = notice(['jhs']);
    final one=statuses([jhs]);
    expect(one[original[0]]!.state, ClassState.ongoing);
    expect(one[original[1]]!.state, ClassState.suspended);
    expect(one[original[2]]!.state, ClassState.ongoing);
    expect(ids(rankFollows(follows, one, at)), [original[1], original[0], original[2]]);
    expect(ids(rankFollows(follows, statuses([notice(previewBasicLevels)]),
        at)), [original[1], original[2], original[0]]);
    expect(ids(rankFollows(follows, statuses([notice(previewAllLevels)]), at)), original);
    expect(ids(rankFollows(follows, statuses([]), at)), original);
    expect(ids(rankFollows(follows.reversed.toList(), statuses([notice(previewBasicLevels)]),
        at)), [original[2], original[1], original[0]]);
    expect(ids(follows), original);
  });

  test('one frozen parser-validated notice remains identical across viewers, missing metadata excludes', () async {
    final item = notice(previewBasicLevels);
    final source = HomePreviewDataSource(HomePreviewScenario.ongoing, clock: ()=>at,
        inputRecords: [item]);
    expect((await source.status(high)).announcementId, item.id);
    expect((await source.notices(high)).single.id, item.id);
    expect(await source.notices(usc), isEmpty);
    expect((await source.status(usc)).state, ClassState.ongoing);
    expect((await source.status(high)).state, ClassState.suspended);
    expect(source.records().single.levelIds, previewBasicLevels);
    expect(item.appliesTo(previewStudent('jhs', cityId: null)), false);
    expect(item.appliesTo(previewStudent('jhs', sector: null)), false);
    expect(item.appliesTo(previewStudent('jhs', cityId: '0731300000')), false);
    final mutant=notice([...previewBasicLevels, 'college']);
    expect(resolvePreviewStatus([mutant], usc, at).state, ClassState.suspended);
  });

  test('cached, wrong-scope and unavailable statuses never gain priority', () {
    final original=ids(follows);
    final states=statuses([notice(['jhs'])]);
    states[original[1]]=states[original[1]]!.asCached();
    expect(ids(rankFollows(follows, states, at)), original);
    states[original[2]]=resolvePreviewStatus([notice(['jhs'])], high, at);
    expect(ids(rankFollows(follows, states, at)), original);
    states[original[1]]=const HomeStatus(state: ClassState.unavailable);
    expect(ids(rankFollows(follows, states, at)), original);
  });

  test('timeless resumption is scoped and does not cancel a later or future interval', () {
    final records=previewTimeline(PreviewAudience(target: high, lgu: false,
        levels: ['jhs'], sectors: []));
    final resumed=records.firstWhere((n)=>n.announcementType==AnnouncementType.resumption);
    expect(resumed.effectiveStart, isNull);
    expect(resumed.effectiveEnd, isNull);
    expect(noticeCurrentlyEffective(resumed, at), false);
    expect(resolvePreviewStatus(records, high, previewAt(8)).state, ClassState.suspended);
    expect(resolvePreviewStatus(records, high, previewAt(9)).state, ClassState.ongoing);
    expect(resolvePreviewStatus(records, high, previewAt(12)).state, ClassState.partial);
    expect(resolvePreviewStatus(records, high, previewAt(15)).state, ClassState.ongoing);
    expect(resolvePreviewStatus(records, highSenior, previewAt(8)).state, ClassState.ongoing);
    final visible=records.where((n)=>n.appliesTo(high)&&!n.publishedAt.isAfter(at)).toList();
    final feed=selectEffectiveFeed(visible, at, isEffective: (n)=>noticeCurrentlyEffective(n, at)&&
      !previewSupersededByResumption(n, visible, high, at));
    expect(feed.featured, isNull);
    expect(feed.others.any((n)=>n.id==resumed.id), true);
  });
}
