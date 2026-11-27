import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/data/preview_school_catalog.dart';
import 'package:ready_to_go/src/data/school_directory.dart';
import 'package:ready_to_go/src/domain/school.dart';

void main() {
  test('USC has exactly three active higher-ed campuses and sector Private', () {
    final usc = PreviewSchoolCatalog.schools.first;
    expect(usc.id, 'usc-preview');
    expect(usc.sector, SchoolSector.private);
    expect(usc.campuses.map((c) => c.name), ['Talamban', 'Downtown', 'South']);
    expect(usc.campuses.map((c) => c.id),
      ['usc-talamban', 'usc-downtown', 'usc-south-higher-ed-v16']);
    for (final campus in usc.campuses) {
      expect(campus.active, true);
      expect(campus.jurisdictionId, '0730600000');
      expect(campus.levels, [EducationLevel.college, EducationLevel.graduate]);
    }
  });

  test('CTU fixture uses public Main Campus with College and Graduate', () {
    final ctu = PreviewSchoolCatalog.schools[1];
    expect(ctu.id, 'ctu-cebu-fixture');
    expect(ctu.name, 'Cebu Technological University');
    expect(ctu.sector, SchoolSector.public);
    expect(ctu.campuses.single.id, 'ctu-cebu-main');
    expect(ctu.campuses.single.name, 'Main Campus');
    expect(ctu.campuses.single.levels,
      [EducationLevel.college, EducationLevel.graduate]);
    expect(ctu.campuses.single.jurisdictionId, '0730600000');
  });

  test('unknown historic USC North and old South are not selectable', () {
    expect(PreviewSchoolCatalog.isSelectable('preview-usc', 'preview-usc-north', 'jhs'), false);
    expect(PreviewSchoolCatalog.isSelectable('preview-usc', 'preview-usc-south', 'college'), false);
    expect(PreviewSchoolCatalog.isSelectable('usc-preview', 'usc-south-higher-ed-v16',
        'graduate'), true);
    expect(PreviewSchoolCatalog.isSelectable('usc-preview', 'usc-talamban', 'jhs'), false);
  });

  test('other preview examples remain separate, not verified authorities', () {
    expect(PreviewSchoolCatalog.schools.length, 4);
    expect(PreviewSchoolCatalog.schools[2].name, 'University of Cebu');
    expect(PreviewSchoolCatalog.schools[3].name,
      'Cebu City National Science High School');
  });

  test('debug preview loads without network', () async {
    final directory = SchoolDirectory(previewCatalog: true);
    final schools = await directory.load();
    expect(schools.length, 4);
    expect(schools.first.name, 'University of San Carlos');
  });

  test('preview does not override configured production HTTPS directory', () async {
    final directory = SchoolDirectory(previewCatalog: false,
      apiUrl: 'http://not-https.example');
    expect(directory.load(), throwsA(isA<DirectoryUnavailable>()));
  });
}
