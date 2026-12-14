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
cp native/android/MainActivity.kt native/android/AdBlock.kt native/android/AdBlockWebView.kt "$kt"/
cp native/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml

# androidx.webkit gives the ad blocker document-start scripts.
if ! grep -q "androidx.webkit" android/app/build.gradle* 2>/dev/null; then
  if [ -f android/app/build.gradle.kts ]; then
    printf '\ndependencies {\n    implementation("androidx.webkit:webkit:1.11.0")\n}\n' >> android/app/build.gradle.kts
  elif [ -f android/app/build.gradle ]; then
    printf "\ndependencies {\n    implementation 'androidx.webkit:webkit:1.11.0'\n}\n" >> android/app/build.gradle
  fi
fi

flutter pub get
echo
echo "Done. Next:  flutter run            (device)"
echo "             flutter build apk       (debug/release APK)"
echo "             flutter build web       (web build in build/web)"
