import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/preview_mode.dart';
import '../domain/school.dart';
import 'preview_school_catalog.dart';

const directoryApiUrl = configuredDirectoryApiBaseUrl;

class DirectoryUnavailable implements Exception {
  const DirectoryUnavailable();
  @override
  String toString() => 'Unable to load schools right now.';
}

/// Uses the trusted HTTPS directory normally. The local school fixture is only
/// accessible in a DEBUG build, never in a release/profile build.
class SchoolDirectory {
  SchoolDirectory({http.Client? client, String? apiUrl, bool? previewCatalog})
      : _client = client ?? http.Client(),
        _apiUrl = apiUrl ?? directoryApiUrl,
        _previewCatalog = previewCatalog ??
            (kDebugMode && (requestedPreviewSchools ||
              (kIsWeb && (apiUrl ?? directoryApiUrl).trim().isEmpty)));

  final http.Client _client;
  final String _apiUrl;
  final bool _previewCatalog;

  Future<List<School>> load() async {
    if (kDebugMode && _previewCatalog) {
      return List<School>.unmodifiable(PreviewSchoolCatalog.schools);
    }
    if (_apiUrl.trim().isEmpty) throw const DirectoryUnavailable();
    try {
      final base = Uri.parse(_apiUrl);
      if (!isAllowedApiBase(base)) throw const DirectoryUnavailable();
      final path = '${base.path.replaceFirst(RegExp(r"/$"), "")}/v1/schools';
      final uri = base.replace(path: path, query: null, fragment: null);
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw const DirectoryUnavailable();
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map || body['schools'] is! List) {
        throw const FormatException('Unexpected directory format');
      }
      final schools = (body['schools'] as List)
          .map((entry) => School.fromJson(Map<String, dynamic>.from(entry as Map)))
          .toList();
      return List.unmodifiable(schools);
    } catch (_) {
      throw const DirectoryUnavailable();
    }
  }
}
