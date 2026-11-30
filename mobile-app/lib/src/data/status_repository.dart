import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/preview_mode.dart';
import '../domain/setup_selection.dart';
import 'school_directory.dart';

class StatusUnavailable implements Exception {
  const StatusUnavailable();
}

/// Displays an authoritative status only if the configured backend expressly
/// supplies the required verified fields. No client-side "no posts = ongoing"
/// inference is performed here.
class VerifiedStatus {
  const VerifiedStatus({
    required this.label,
    required this.issuer,
    required this.updatedAt,
    required this.details,
  });

  final String label;
  final String issuer;
  final DateTime updatedAt;
  final String details;

  factory VerifiedStatus.fromJson(Map<String, dynamic> json) {
    if (json['official'] != true) throw const FormatException('Not authoritative');
    final label = json['statusLabel'];
    final issuer = json['issuer'];
    final updated = json['updatedAt'];
    final details = json['details'];
    if (label is! String || label.isEmpty ||
        issuer is! String || issuer.isEmpty ||
        updated is! String || details is! String) {
      throw const FormatException('Incomplete status');
    }
    return VerifiedStatus(
      label: label,
      issuer: issuer,
      details: details,
      updatedAt: DateTime.parse(updated),
    );
  }
}

class StatusRepository {
  StatusRepository({http.Client? client, String? apiUrl})
      : _client = client ?? http.Client(), _apiUrl = apiUrl ?? directoryApiUrl;
  final http.Client _client;
  final String _apiUrl;

  Future<VerifiedStatus> load(StudentProfile profile) async {
    if (_apiUrl.isEmpty) throw const StatusUnavailable();
    try {
      final base = Uri.parse(_apiUrl);
      if (!isAllowedApiBase(base)) throw const StatusUnavailable();
      final path = '${base.path.replaceFirst(RegExp(r"/$"), "")}/v1/student/status';
      final uri = base.replace(path: path, queryParameters: {
        'schoolId': profile.schoolId,
        'campusId': profile.campusId,
        'levelId': profile.educationLevel,
      });
      final response = await _client.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw const StatusUnavailable();
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map) throw const StatusUnavailable();
      return VerifiedStatus.fromJson(Map<String, dynamic>.from(json));
    } catch (_) {
      throw const StatusUnavailable();
    }
  }
}
