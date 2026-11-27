import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ready_to_go/src/data/school_directory.dart';

void main() {
  test('loads only the schools provided by configured HTTPS directory', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://trusted.example/v1/schools');
      return http.Response(jsonEncode({
        'schools': [
          {
            'id': 'x', 'name': 'Actual supported school',
            'campuses': [
              {
                'id': 'c', 'name': 'Real campus',
                'city': 'Cebu City', 'levels': ['college'],
              },
            ],
          },
        ],
      }), 200);
    });
    final schools = await SchoolDirectory(
      client: client, apiUrl: 'https://trusted.example',
    ).load();
    expect(schools.single.id, 'x');
    expect(schools.single.campuses.single.id, 'c');
  });

  test('directory fails without HTTPS instead of inventing schools', () async {
    final dir = SchoolDirectory(apiUrl: 'http://insecure.example');
    expect(dir.load(), throwsA(isA<DirectoryUnavailable>()));
  });

  test('directory fails closed on backend error', () async {
    final client = MockClient((request) async => http.Response('error', 503));
    final dir = SchoolDirectory(client: client, apiUrl: 'https://trusted.example');
    expect(dir.load(), throwsA(isA<DirectoryUnavailable>()));
  });
}
