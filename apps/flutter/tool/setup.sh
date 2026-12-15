#!/usr/bin/env bash
# One-time setup for the Hivvo Flutter app (run inside apps/flutter, e.g. from QuantumIDE's terminal).
#
# `flutter create` generates the android/ and web/ platform folders (they depend on the Flutter
# version you have installed). This script then adds Hivvo's small Kotlin layer on top:
# invite links, picture-in-picture and the ad-blocking WebView.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v flutter >/dev/null || { echo "flutter not found in PATH"; exit 1; }

if [ ! -d android ]; then
  # flutter create would overwrite our pubspec and lib/, so set them aside and put them back.
  tmp="$(mktemp -d)"
  cp -r lib pubspec.yaml analysis_options.yaml "$tmp"/
  flutter create --org com.me --project-name hivvo --platforms=android,web .
  rm -rf lib && cp -r "$tmp/lib" lib
  cp "$tmp/pubspec.yaml" pubspec.yaml
  cp "$tmp/analysis_options.yaml" analysis_options.yaml
  rm -rf test
fi

kt=android/app/src/main/kotlin/com/me/hivvo
mkdir -p "$kt"
cp native/android/*.kt "$kt"/
cp native/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
# App icon, splash screen and launch theme.
rm -f android/app/src/main/res/drawable-v21/launch_background.xml android/app/src/main/res/drawable/launch_background.xml
cp -r native/android/res/. android/app/src/main/res/

# Extra Android libraries for the Kotlin layer: androidx.webkit (ad-block scripts at page start)
# and Media3 ExoPlayer (the video player).
add_dep() {
  local dep="$1" file
  for file in android/app/build.gradle.kts android/app/build.gradle; do
    [ -f "$file" ] || continue
    grep -q "$dep" "$file" && return 0
    if [[ "$file" == *.kts ]]; then
      printf '\ndependencies {\n    implementation("%s")\n}\n' "$dep" >> "$file"
    else
      printf "\ndependencies {\n    implementation '%s'\n}\n" "$dep" >> "$file"
    fi
    return 0
  done
}
add_dep "androidx.webkit:webkit:1.11.0"
add_dep "androidx.media3:media3-exoplayer:1.4.1"

flutter pub get
echo
echo "Done. Next:  flutter run            (device)"
echo "             flutter build apk       (debug/release APK)"
echo "             flutter build web       (web build in build/web)"
