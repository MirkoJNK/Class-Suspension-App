import 'package:flutter/foundation.dart';

/// School choices used only while visually reviewing the first-time onboarding.
///
/// A normal Chrome debug run with no directory API configured enables preview
/// schools automatically. On any debug target they can also be explicitly
/// requested with --dart-define=READY_TO_GO_PREVIEW_SCHOOLS=true.
///
/// Release/profile builds can NEVER activate the local preview catalog.
const configuredDirectoryApiBaseUrl =
    String.fromEnvironment('READY_TO_GO_API_BASE_URL');
const requestedPreviewSchools =
    bool.fromEnvironment('READY_TO_GO_PREVIEW_SCHOOLS', defaultValue: false);

bool isAllowedApiBase(Uri base) {
  if (base.host.isEmpty || base.userInfo.isNotEmpty) return false;
  if (base.scheme == 'https') return true;
  return kDebugMode && base.scheme == 'http' &&
      const {'localhost', '127.0.0.1', '::1'}.contains(base.host);
}

bool get previewSchoolsEnabled =>
    kDebugMode &&
    (requestedPreviewSchools ||
        (kIsWeb && configuredDirectoryApiBaseUrl.trim().isEmpty));
