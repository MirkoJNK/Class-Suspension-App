# Ready to Go — Mobile App

Flutter student frontend for class status, official announcements, weather and school preferences. The app supports first-time setup and multiple followed school/campus/level profiles. The local developer preview is not an authoritative source of class status.

## Run in Chrome

Install the Flutter SDK (the Dart constraint is in `pubspec.yaml`) and Chrome. Open this folder in a terminal:

```sh
flutter pub get
flutter run -d chrome
```

If Flutter reports missing platform scaffolding, use `flutter create --project-name ready_to_go --org com.readytogo --platforms=web .` to generate it without overwriting the existing source or assets. The included `web/` files preserve the application web entry point. Chrome debug without a configured API enables the local preview catalog. The developer controls are in Settings.

## Native development

The supplied frontend baseline did not include generated Android/iOS projects or a Dart lockfile. Use the existing bootstrap scripts to generate platform scaffolding and fetch dependencies. On Windows, open PowerShell in this directory:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\bootstrap_windows.ps1
```

On macOS/Linux, use `bash scripts/bootstrap.sh` (iOS is generated only on macOS). Android/iOS SDK configuration, platform notification permissions, production signing and release verification are still required. Commit the generated `pubspec.lock` after successful dependency resolution; do not commit machine-local signing files or caches.

For an Android debug preview, use `flutter run -d <device-id> --dart-define=READY_TO_GO_PREVIEW_SCHOOLS=true`. A release build must not use the debug fixtures.

## Source layout

```text
lib/
  main.dart            Application entry and profile routing
  src/
    config/            Debug/API configuration
    data/              Directory, status, weather, profile/settings and preview data
    domain/            School, selection, announcement and weather models
    features/          Onboarding, auth, home, feed, details, weather, settings, developer
    services/          Audio, authentication, permission and reminder boundaries
    theme/             Typography, color and announcement semantics
    widgets/           Shared controls, mascot and illustrations
assets/                Original illustrations, mascot, narration and effects
web/                   Flutter web entry and manifest
scripts/               Platform setup helpers
test/                  Automated Flutter tests
docs/                  Backend integration guide
```

The existing feature-based Dart architecture is preserved. All audio paths and illustration assets are kept, including playback-specific audio copies required by the current platform code.

## Checks

```sh
flutter analyze --no-fatal-infos
flutter test
flutter test --dart-define=READY_TO_GO_PREVIEW_SCHOOLS=true test/developer_preview_widget_test.dart
flutter build web
```

The Flutter SDK was not available during handover preparation, so compilation, runtime and Dart tests must be run on the team's development machine. The source cleanup does not claim successful native builds.

## Backend handover

See [Backend integration](docs/backend-integration.md). The source provides typed directory, status, announcements and authentication boundaries. Production authentication, push delivery and the trusted status resolver are not connected. Use the dashboard's current backend contract for coordinated type and lifecycle semantics.
