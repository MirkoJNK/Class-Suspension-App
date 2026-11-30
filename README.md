# Ready to Go

The admin dashboard and Android student app can use the shared `ready-to-go-64f0e`
Firebase project from a local checkout. The dashboard talks to live Firebase
Authentication and Firestore. The student app connects to the dashboard's local
API for the school directory, class status, and push registration.

## Set up the live dashboard

Install Node.js 22, Google Cloud CLI, and Git. Clone the fork or pull the latest
`main` in your existing fork checkout. Run the following from the repository root.

1. Use your own Google account to authenticate the local backend. Ask the project
   maintainer for **Service Account Token Creator** on
   `rtg-local-dashboard@ready-to-go-64f0e.iam.gserviceaccount.com` if you do not
   already have permission to impersonate it. [Google Cloud ADC setup](https://docs.cloud.google.com/docs/authentication/set-up-adc-local-dev-environment)

   ```powershell
   gcloud auth application-default login --impersonate-service-account=rtg-local-dashboard@ready-to-go-64f0e.iam.gserviceaccount.com
   ```

2. Open Firebase **Project settings → General → Your apps** and copy the
   `apiKey` from the Admin Dashboard web app's SDK configuration. Run this
   PowerShell block. It preserves an existing local configuration file and
   generates a session secret for this workstation.

   ```powershell
   if (-not (Test-Path 'functions/.env.local-cloud')) {
     $webApiKey = Read-Host 'Firebase web API key for Admin Dashboard'
     if ($webApiKey -notmatch '^AIza[A-Za-z0-9_-]+$') { throw 'Enter the Firebase web API key.' }
     $sessionSecret = node -p "require('node:crypto').randomBytes(32).toString('hex')"
     if ($LASTEXITCODE -ne 0 -or $sessionSecret -notmatch '^[a-f0-9]{64}$') {
       throw 'Could not create the local session secret.'
     }
     @(
       'RTG_FIREBASE_PROJECT_ID=ready-to-go-64f0e'
       "RTG_FIREBASE_WEB_API_KEY=$webApiKey"
       "RTG_ADMIN_SESSION_SECRET=$sessionSecret"
     ) | Set-Content 'functions/.env.local-cloud' -Encoding ascii
   }
   ```

3. Install dependencies and start the dashboard.

   ```powershell
   npm ci --prefix functions
   npm ci --prefix admin-dashboard
   $env:NODE_USE_SYSTEM_CA = '1'
   npm --prefix admin-dashboard run dev:cloud
   ```

Open [the local dashboard](http://localhost:5176/) and sign in with an app admin
account assigned by the project maintainer. Google Cloud access lets you run
the backend. Ready to Go school and system administrator roles come from the app.
Each teammate running the backend needs their own credentials and session secret.
Keep the generated `.env.local-cloud` and Google credentials local.

## Run Android against the live project

Keep the dashboard terminal running. Install Flutter, Android Studio and a
Google Play-enabled Android emulator, or connect a USB-debugging-enabled Android
phone with Google Play services. The Android build was verified with Flutter
3.47.9, Android SDK 36 and a Google Play Android 15 emulator.

In Firebase **Project settings → General → Your apps**, download
`google-services.json` for Android package `com.readytogo.ready_to_go`. Place it
at `mobile-app/android/app/google-services.json`. From the repository root,
generate the local Flutter configuration and start the app:

```powershell
Set-Location mobile-app
$firebase = Get-Content 'android/app/google-services.json' -Raw | ConvertFrom-Json
$androidApp = $firebase.client |
  Where-Object { $_.client_info.android_client_info.package_name -eq 'com.readytogo.ready_to_go' } |
  Select-Object -First 1
if ($firebase.project_info.project_id -ne 'ready-to-go-64f0e' -or -not $androidApp) {
  throw 'Download the Ready to Go Android app configuration.'
}
[ordered]@{
  READY_TO_GO_API_BASE_URL = 'http://127.0.0.1:5176'
  READY_TO_GO_FIREBASE_PROJECT_ID = $firebase.project_info.project_id
  READY_TO_GO_FIREBASE_API_KEY = $androidApp.api_key[0].current_key
  READY_TO_GO_FIREBASE_APP_ID = $androidApp.client_info.mobilesdk_app_id
  READY_TO_GO_FIREBASE_SENDER_ID = $firebase.project_info.project_number
} | ConvertTo-Json | Set-Content 'android-firebase.local.json' -Encoding ascii
flutter pub get
adb devices
$device = Read-Host 'Enter the Android device ID shown above'
adb -s $device reverse tcp:5176 tcp:5176
flutter run --debug -d $device --dart-define-from-file=android-firebase.local.json
```

Use the demo student `student@example.com` with the password shared by the
maintainer. Choose **Ready to Go Demo University → Demo Main Campus → College**,
enable **Class notifications**, and allow notifications when Android prompts.
The app registers that device in live Firestore. A project maintainer can
target the registered demo device using **Send test message** in Firebase
Messaging. The optional Android delivery worker can also send notifications from
new announcements. [Enable automatic Android delivery](functions/README.md#automatic-android-delivery).
[Firebase's Android test instructions](https://firebase.google.com/docs/cloud-messaging/flutter/get-started#send_a_test_notification_message)

The Android client JSON and generated Flutter configuration are local files.
Use an HTTPS API base URL for release builds.

- [Student web, Google sign-in, and web push configuration](mobile-app/README.md)
- [Backend, emulator and co-admin instructions](functions/README.md)
