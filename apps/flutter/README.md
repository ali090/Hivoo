# Hivvo (Flutter)

One Flutter app for Android and web. The Cloudflare Worker (`apps/server`) stays TypeScript.
The old Kotlin app (`apps/android`) and React app (`apps/web`) keep working until this one is proven.

## Build (QuantumIDE terminal, or any machine with Flutter 3.22+)

```bash
cd apps/flutter
bash tool/setup.sh            # generates android/ + web/, adds the Kotlin layer, runs pub get
flutter build apk --debug     # Android  -> build/app/outputs/flutter-apk/app-debug.apk
flutter build web --release   # Web      -> build/web
```

`setup.sh` is only needed once (it is skipped if `android/` already exists, but the Kotlin
files are always re-copied from `native/android/`).

## Layout

- `lib/core` — models, REST client, live chat socket, controller (state), prefs, strings (ar/en).
- `lib/ui` — screens and widgets.
- `native/android` — the small Kotlin layer: invite links, picture-in-picture, ad-block WebView.

## Notes

- Android talks to `https://hivvo.luyaluya131.workers.dev`; on the web the page origin is the API.
- GIFs need the Worker secret `GIPHY_API_KEY`.
- Web video pages play in an `<iframe>`; the ad blocker (host list, pop-ups, redirects) is Android-only.
