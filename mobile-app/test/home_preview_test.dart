import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/home_preview_data.dart';
import 'package:ready_to_go/src/domain/home_models.dart';
import 'package:ready_to_go/src/domain/school.dart';
import 'package:ready_to_go/src/features/feed/feed_effective_selection.dart';
import 'package:ready_to_go/src/features/feed/feed_query.dart';
import 'package:ready_to_go/src/features/home/home_ui_parts.dart';

final profile = previewStudent('college');

void main() {
  test('registry has unique stable IDs and every category has entries', () {
    expect(HomePreviewScenario.values.map((s) => s.name).toSet().length,
      HomePreviewScenario.values.length);
    expect(HomePreviewScenario.values.map((s) => s.group).toSet(), PreviewGroup.values.toSet());
    for (final scenario in HomePreviewScenario.values) {
      expect(scenario.displayName.trim(), isNotEmpty);
      expect(scenario.expected.trim(), isNotEmpty);
      final source = HomePreviewDataSource(scenario);
      final records = source.records();
      expect(records.map((n) => n.id).toSet().length, records.length);
    }
  });

  test('semantic states are derived from applicable records, not forced outputs', () async {
    for (final entry in {HomePreviewScenario.ongoing: ClassState.ongoing,
        HomePreviewScenario.suspended: ClassState.suspended,
        HomePreviewScenario.partial: ClassState.partial,
        HomePreviewScenario.waiting: ClassState.waiting,
        HomePreviewScenario.resumption: ClassState.ongoing}.entries) {
      final source = HomePreviewDataSource(entry.key);
      expect((await source.status(profile)).state, entry.value);
    }
  });

  test('BE-01: one unchanged record across all six levels, sectors and cities', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.basicEducation);
    final record = source.records().single;
    expect(record.id, 'BE-01');
    expect(record.levelIds, ['preschool', 'elementary', 'jhs', 'shs']);
    for (final sector in [SchoolSector.private, SchoolSector.public, null]) {
      for (final city in ['0730600000', '0731300000', null]) {
        for (final level in ['preschool', 'elementary', 'jhs', 'shs', 'college', 'graduate']) {
          final viewer = previewStudent(level, sector: sector, cityId: city);
          final affected = sector != null && city == '0730600000' &&
            ['preschool', 'elementary', 'jhs', 'shs'].contains(level);
          final result = resolvePreviewStatus(source.records(), viewer, previewAt(10));
          expect(result.state, affected ? ClassState.suspended : ClassState.ongoing,
            reason: '$level, $sector, $city');
          expect(result.announcementId, affected ? 'BE-01' : null);
          expect(filterFeedArchive(source.records(), viewer, const FeedQuery()).length,
              affected ? 1 : 0);
          expect(previewExpectedState(source.scenario, viewer, previewAt(10)), result.state);
          expect(source.records().single.id, record.id);
          expect(source.records().single.levelIds, record.levelIds);
        }
      }
    }
    final jhs = await source.status(previewStudent('jhs'));
    expect(jhs.announcementId, 'BE-01');
    expect((await source.notices(previewStudent('jhs'))).single.id, 'BE-01');
    expect(await source.notices(profile), isEmpty);
    // Mutation sanity: broadening the notice to College would violate the
    // independent negative oracle. This intentionally mutated input never ships.
    final mutant = HomeNotice(id: record.id, title: record.title, issuer: record.issuer,
      publishedAt: record.publishedAt, message: record.message, effectiveStart: record.effectiveStart,
      effectiveEnd: record.effectiveEnd, issuerOrganizationId: record.issuerOrganizationId,
      issuerType: record.issuerType, jurisdictionId: record.jurisdictionId,
      schoolSectors: record.schoolSectors, levelIds: [...record.levelIds, 'college'],
      announcementType: record.announcementType, arrangement: record.arrangement,
      lifecycle: record.lifecycle, campusCoverage: record.campusCoverage);
    expect(resolvePreviewStatus([mutant], profile, previewAt(10)).state, ClassState.suspended);
    expect(previewExpectedState(source.scenario, profile, previewAt(10)), ClassState.ongoing);
  });

  test('school/campus/level intersections and missing metadata fail closed', () {
    final subset = HomePreviewDataSource(HomePreviewScenario.campusSubset).records();
    final all = HomePreviewDataSource(HomePreviewScenario.schoolWide).records();
    for (final p in previewComparisonProfiles) {
      final expectedSubset = p.schoolId == 'qa-school' && p.campusId == 'qa-main' && p.educationLevel == 'college';
      expect(subset.single.appliesTo(p), expectedSubset);
      final expectedAll = p.schoolId == 'qa-school' && ['college', 'graduate'].contains(p.educationLevel);
      expect(all.single.appliesTo(p), expectedAll);
    }
    final incomplete = HomePreviewDataSource(HomePreviewScenario.missingScope).records();
    expect(incomplete.every((n) => !n.appliesTo(profile)), isTrue);
    final schoolBasic = HomePreviewDataSource(HomePreviewScenario.basicSchool).records().single;
    expect(schoolBasic.appliesTo(previewStudent('jhs', campus: 'qa-annex')), isTrue);
    expect(schoolBasic.appliesTo(previewStudent('jhs', otherSchool: true)), isFalse);
  });

  test('all six levels and both sector fixtures have independent negative cases', () {
    for (final scenario in [HomePreviewScenario.collegeOnly, HomePreviewScenario.graduateOnly,
        HomePreviewScenario.publicLguFull, HomePreviewScenario.privateLguFull]) {
      final source = HomePreviewDataSource(scenario);
      for (final p in previewComparisonProfiles) {
        expect(resolvePreviewStatus(source.records(), p, previewAt(10)).state,
          previewExpectedState(scenario, p, previewAt(10)));
      }
    }
  });

  test('partial preview has exact morning boundary and matching detail', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.partial);
    final status = await source.status(profile);
    expect(status.effectiveStart, previewAt(6));
    expect(status.effectiveEnd, previewAt(12));
    expect(formatStatusEffectivePeriod(status), contains(' until '));
    expect((await source.notices(profile)).single.id, status.announcementId);
  });

  test('Manila cutoff, half-open effective interval, calendar rollover', () {
    final time = HomePreviewDataSource(HomePreviewScenario.expiry).records();
    expect(resolvePreviewStatus([], profile, previewAt(5, 59, 59)).state, ClassState.waiting);
    expect(resolvePreviewStatus([], profile, previewAt(6)).state, ClassState.ongoing);
    expect(resolvePreviewStatus([], profile, previewAt(6, 0, 1)).state, ClassState.ongoing);
    expect(resolvePreviewStatus(time, profile, previewAt(7, 59, 59)).state, ClassState.ongoing);
    expect(resolvePreviewStatus(time, profile, previewAt(8)).state, ClassState.partial);
    expect(resolvePreviewStatus(time, profile, previewAt(11, 59, 59)).state, ClassState.partial);
    expect(resolvePreviewStatus(time, profile, previewAt(12)).state, ClassState.ongoing);
    final pm = HomePreviewDataSource(HomePreviewScenario.afternoon).records();
    expect(resolvePreviewStatus(pm, profile, previewAt(12)).state, ClassState.partial);
    expect(resolvePreviewStatus(pm, profile, previewAt(18)).state, ClassState.ongoing);
    final custom = HomePreviewDataSource(HomePreviewScenario.customWindow).records();
    expect(resolvePreviewStatus(custom, profile, previewAt(9, 29, 59)).state, ClassState.ongoing);
    expect(resolvePreviewStatus(custom, profile, previewAt(9, 30)).state, ClassState.partial);
    expect(resolvePreviewStatus(custom, profile, previewAt(11, 15)).state, ClassState.ongoing);
    expect(filterFeedArchive(time, profile, const FeedQuery()).single.id, 'TM-04');
    expect(selectEffectiveFeed(time, previewAt(12)).featured, isNull);
    final calendar = HomePreviewDataSource(HomePreviewScenario.calendarDate).records();
    expect(resolvePreviewStatus(calendar, profile, previewAt(23, 59, 59)).state, ClassState.suspended);
    expect(resolvePreviewStatus(calendar, profile, previewAt(24)).state, ClassState.waiting);
  });

  test('future publication and lifecycle exclusions never change status or active feed', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.futureFull);
    final visible = await source.notices(profile);
    expect(visible.map((n) => n.id), ['TM-01']);
    expect(noticeStartsLater(visible.single, source.now), isTrue);
    expect((await source.status(profile)).state, ClassState.ongoing);
    final lifecycle = HomePreviewDataSource(HomePreviewScenario.lifecycle);
    expect(await lifecycle.notices(profile), isEmpty);
    expect((await lifecycle.status(profile)).state, ClassState.ongoing);
  });

  test('conflict policies are separately evaluated; unresolved ties fail closed', () async {
    final original = HomePreviewDataSource(HomePreviewScenario.schoolPolicy);
    final proposed = HomePreviewDataSource(HomePreviewScenario.proposedPolicy);
    expect(original.records().map((n) => n.id), proposed.records().map((n) => n.id));
    expect((await original.status(profile)).state, ClassState.ongoing);
    expect((await proposed.status(profile)).state, ClassState.suspended);
    expect(resolvePreviewStatus(proposed.records(), profile, previewAt(12),
        proposedLguPolicy: true).state, ClassState.ongoing);
    expect((await HomePreviewDataSource(HomePreviewScenario.lguExpired).status(profile)).state,
        ClassState.suspended);
    expect((await HomePreviewDataSource(HomePreviewScenario.unresolvedPolicy).status(profile)).state,
        ClassState.unavailable);
  });

  test('matching emergency and status share same audience; info does not resolve status', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.emergency);
    final notices = await source.notices(profile);
    expect(relevantRecentNotices(notices, profile).length, 2);
    expect(activeEmergency(notices, profile, source.now)?.id, 'EM-01');
    expect(activeEmergency(source.records(), previewStudent('college',
        otherSchool: true), source.now), isNull);
    expect((await source.status(profile)).state, ClassState.suspended);
    final info = HomePreviewDataSource(HomePreviewScenario.ongoingWeather);
    expect((await info.status(profile)).state, ClassState.ongoing);
    expect((await info.notices(profile)).length, 2);
    final resolved = HomePreviewDataSource(HomePreviewScenario.resolvedEmergency);
    expect(activeEmergency(resolved.records(), profile, resolved.now), isNull);
  });

  test('all six types remain in feed; declared timestamps and IDs stay fixed when clock changes', () async {
    var time = previewAt(10);
    final source = HomePreviewDataSource(HomePreviewScenario.allTypes, clock: () => time);
    final notices = await source.notices(profile);
    expect(notices.map((n) => n.announcementType).toSet(), AnnouncementType.values.toSet());
    final before = source.records().map((n) => [n.id, n.effectiveStart, n.effectiveEnd]).toList();
    time = previewAt(11);
    expect(source.records().map((n) => [n.id, n.effectiveStart, n.effectiveEnd]).toList(), before);
    expect((await source.status(profile)).announcementId, 'TY-03');
  });

  test('distinct multi-school records, archived feed, and incoming notice', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.multipleSchools);
    expect((await source.status(profile)).state, ClassState.suspended);
    expect((await source.status(previewStudent('college', campus: 'qa-annex'))).state,
        ClassState.partial);
    final other = previewStudent('college', sector: SchoolSector.public, otherSchool: true);
    expect((await source.status(other)).state, ClassState.ongoing);
    expect((await source.notices(other)).single.id, 'MS-04');
    final archive = HomePreviewDataSource(HomePreviewScenario.feedNewArrivals);
    expect((await archive.notices(profile)).length, 81);
    await archive.notices(profile);
    expect((await archive.notices(profile)).length, 82);
    final fresh = HomePreviewDataSource(HomePreviewScenario.feedNewArrivals);
    expect((await fresh.notices(profile)).length, 81);
  });

  test('retry and cache behavior remain independent of production storage', () async {
    final source = HomePreviewDataSource(HomePreviewScenario.retryRecovery);
    await expectLater(source.status(profile), throwsA(isA<Exception>()));
    expect((await source.status(profile)).state, ClassState.ongoing);
    final offline = HomePreviewDataSource(HomePreviewScenario.offlineCached);
    expect((await offline.status(profile)).cached, isTrue);
    expect((await offline.weather(profile)).cached, isTrue);
    expect((await offline.notices(profile)).every((n) => n.cached), isTrue);
  });

  test('announcement bodies do not show developer-only filler', () async {
    for (final n in await HomePreviewDataSource(HomePreviewScenario.emergency).notices(profile)) {
      for (final prohibited in ['preview only', 'fictional', 'developer ux']) {
        expect(n.message.toLowerCase(), isNot(contains(prohibited)));
      }
    }
  });
}
