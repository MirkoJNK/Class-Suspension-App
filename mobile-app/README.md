# Ready to Go — Mobile App

Flutter student frontend for class status, official announcements, weather and school preferences. The app supports first-time setup and multiple followed school/campus/level profiles. The local developer preview is not an authoritative source of class status.

## Run in Chrome

Install the Flutter SDK (the Dart constraint is in `pubspec.yaml`) and Chrome. Open this folder in a terminal:

```sh
flutter pub get
flutter run -d chrome
```

If Flutter reports missing platform scaffolding, use `flutter create --project-name ready_to_go --org com.readytogo --platforms=web .` to generate it without overwriting the existing source or assets. The included `web/` files preserve the application web entry point. Chrome debug without a configured API enables the local preview catalog. The developer controls are in Settings.

### Student authentication

Enable Email/Password in the intended Firebase project. Use that project's registered Firebase app configuration for the target platform. The Flutter app uses Firebase Authentication for student registration, sign-in, password resets, and session restoration. Builds without Auth settings continue to support guest onboarding.

For example, place the target configuration in a local JSON file outside the repository and pass it with `--dart-define-from-file`:

```json
{
  "READY_TO_GO_API_BASE_URL": "https://your-student-api.example",
  "READY_TO_GO_FIREBASE_PROJECT_ID": "your-firebase-project-id",
  "READY_TO_GO_FIREBASE_API_KEY": "your-app-api-key",
  "READY_TO_GO_FIREBASE_APP_ID": "your-platform-app-id",
  "READY_TO_GO_FIREBASE_SENDER_ID": "your-messaging-sender-id",
  "READY_TO_GO_FIREBASE_AUTH_DOMAIN": "your-firebase-project-id.firebaseapp.com"
}
```

```sh
flutter run -d chrome --dart-define-from-file=../mobile-auth.local.json
```

For web Google sign-in, also enable the Google provider, authorize the web app's host in Firebase Authentication, and set `READY_TO_GO_GOOGLE_SIGN_IN` to `true`. Native Google sign-in still requires platform integration. The client configuration uses Firebase app identifiers. Keep Admin SDK credentials and server session secrets on the backend.

### Web push registration

Set `READY_TO_GO_WEB_PUSH_KEY` to the public Web Push certificate key from the
same Firebase project. Serve the included `firebase-messaging-sw.js` at the root
of the web origin along with a `firebase-push-config.js` file assigning
`self.readyToGoFirebaseOptions` to the Firebase web app's client configuration.
Serve both scripts with a JavaScript content type.
Use the same `apiKey`, `appId`, `projectId`, `messagingSenderId`, and
`authDomain` supplied to the Flutter build. Serve this from HTTPS, or use a
debug build on localhost for development.

A signed-in student with browser notification permission and a saved campus
can register through the existing notification settings. The app sends the
followed school, campus and level as well as category preferences to the
Firebase-backed API at `READY_TO_GO_API_BASE_URL`. Current web builds use
Firebase's service worker for background notifications. In a debug browser
preview, foreground receipts log the FCM message ID.

### Android push registration

Use a Google Play-enabled Android device or emulator. In the Firebase project,
select the Android app with package name `com.readytogo.ready_to_go`, then put
its `google-services.json` in `android/app/`. Use that Android app's client
API key, app ID, project ID and sender ID in the same local Flutter configuration
described above. Keep the client configuration local to your environment.

For the local Firebase-connected backend on port 5176, set
`READY_TO_GO_API_BASE_URL` to `http://127.0.0.1:5176` in that configuration.
With the Android device connected, reverse the port and run the debug build:

```sh
adb reverse tcp:5176 tcp:5176
flutter run --dart-define-from-file=../android-firebase.local.json
```

Sign in with a demo student, follow a campus and allow notifications. The app
registers the device and saved notification preferences with the Firebase-backed
API. Use Firebase Messaging's **Send test message** for one registered device.
Production Android builds require an HTTPS API base URL. Automatic delivery for
published announcements and iOS push setup remain pending.

To test email/password with the Firebase Auth emulator, use a debug build with a `demo-` Firebase project ID and set `READY_TO_GO_AUTH_EMULATOR_HOST` and `READY_TO_GO_AUTH_EMULATOR_PORT` (default `9099`). Use the host address visible to the target device. Open the web preview as `localhost` when testing session restoration. Student sign-in currently leaves followed campuses and settings on the device.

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

See [Backend integration](docs/backend-integration.md) for the directory, status, and announcement contracts. Student authentication setup is described above. Account synchronization and push delivery are separate integration work.
