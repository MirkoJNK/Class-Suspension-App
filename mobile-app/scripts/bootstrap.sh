#!/usr/bin/env bash
set -euo pipefail
if ! command -v flutter >/dev/null 2>&1; then
  echo 'Flutter SDK was not found on PATH. Install Flutter, then run this script again.' >&2
  exit 1
fi
cd "$(dirname "$0")/.."
flutter create --project-name ready_to_go --org com.readytogo --platforms=android .
if [[ "$(uname -s)" == "Darwin" ]]; then
  flutter create --project-name ready_to_go --org com.readytogo --platforms=ios .
fi
# Request notifications only after the student chooses On and taps Continue.
python3 - <<'PY'
from pathlib import Path
path=Path('android/app/src/main/AndroidManifest.xml')
if path.exists():
 s=path.read_text()
 permission='<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />'
 if permission not in s:
  s=s.replace('<manifest ', '<manifest ', 1)
  i=s.index('>',s.index('<manifest'))+1
  s=s[:i]+'\n    '+permission+s[i:]
  path.write_text(s)
PY
flutter pub get
flutter analyze
flutter test
printf '\nStage 1 source setup complete. Check README for required backend contracts and mobile platform configuration.\n'
