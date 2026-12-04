#!/usr/bin/env bash
# Android debug APK (sideload only; never uploaded to a store).
#   tools/build_android.sh            -> builds/riven-codex-<version>-debug.apk, then apksigner verify + aapt badging
# Toolchain (Godot 4.7 docs, gradle build off so no NDK / CMake needed):
#   JDK 17 at /workspace/jdk/current, SDK at /workspace/android-sdk with platform-tools, build-tools;35.0.1,
#   platforms;android-35, cmdline-tools;latest. Debug keystore /workspace/android-keys/debug.keystore
#   (alias androiddebugkey / android), kept out of git. Override with JAVA_HOME / ANDROID_HOME / DEBUG_KEYSTORE.
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME=${JAVA_HOME:-/workspace/jdk/current}
export PATH="$JAVA_HOME/bin:$PATH"
export ANDROID_HOME=${ANDROID_HOME:-/workspace/android-sdk}
KS=${DEBUG_KEYSTORE:-/workspace/android-keys/debug.keystore}
BT="$ANDROID_HOME/build-tools/35.0.1"
VER=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
OUT="builds/riven-codex-${VER}-debug.apk"
[ -x "$JAVA_HOME/bin/java" ] || { echo "no JDK 17 at $JAVA_HOME"; exit 1; }
[ -x "$ANDROID_HOME/platform-tools/adb" ] && [ -x "$BT/apksigner" ] || { echo "Android SDK incomplete at $ANDROID_HOME"; exit 1; }
if [ ! -f "$KS" ]; then   # standard debug key, made once
  mkdir -p "$(dirname "$KS")"
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KS" -storepass android -alias androiddebugkey -keypass android \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
fi
# Editor settings carry the SDK / JDK paths (a fresh box has none yet); the keystore goes in through Godot's env vars.
ES=$(ls ~/.config/godot/editor_settings-4.*.tres 2>/dev/null | head -1 || true)
if [ -n "$ES" ]; then
  python3 - "$ES" "$JAVA_HOME" "$ANDROID_HOME" "$KS" <<'PY'
import sys, re
p, jdk, sdk, ks = sys.argv[1:]
s = open(p).read()
for k, v in [("java_sdk_path", jdk), ("android_sdk_path", sdk), ("debug_keystore", ks), ("debug_keystore_user", "androiddebugkey"), ("debug_keystore_pass", "android")]:
    line = 'export/android/%s = "%s"' % (k, v)
    if re.search(r'^export/android/%s = .*$' % k, s, re.M):
        s = re.sub(r'^export/android/%s = .*$' % k, line, s, flags=re.M)
    else:
        s = s.rstrip("\n") + "\n" + line + "\n"
open(p, "w").write(s)
PY
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KS" GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
mkdir -p builds
rm -f "$OUT"
timeout 600 godot --headless --path . --export-debug "Android" "$OUT" 2>&1 | grep -vE "^\s*$" | tail -20
[ -f "$OUT" ] || { echo "ANDROID EXPORT FAILED"; exit 1; }
echo "== apksigner"
"$BT/apksigner" verify --verbose "$OUT" | head -8
echo "== badging"
"$BT/aapt" dump badging "$OUT" | grep -E "^package:|sdkVersion|targetSdkVersion|application-label:|native-code|uses-feature|densities" || true
"$BT/aapt" dump xmltree "$OUT" AndroidManifest.xml | grep -E "screenOrientation" | head -2 || true
ls -l "$OUT" | awk '{print "APK", $5, "bytes", $NF}'
