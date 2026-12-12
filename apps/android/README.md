# Hivvo for Android / هيفو للأندرويد

Native Kotlin app (Jetpack Compose) for the Hivvo Cloudflare backend.
تطبيق أندرويد أصلي بلغة Kotlin يتصل بسيرفر Hivvo على Cloudflare.

## Build on Android Code Studio / البناء من Android Code Studio

(You can open either the repo root or `apps/android`; both work. If you see "No application modules found", run Gradle sync first / شغّل Sync أولاً.)

1. Download the repo as ZIP from GitHub (Code → Download ZIP) and unzip it. / نزّل المشروع ZIP وفك الضغط.
2. Open the **`apps/android`** folder as the project (not the repo root). / افتح مجلد `apps/android` كمشروع.
3. Wait for Gradle sync, then build the **debug** APK: `assembleDebug`.
4. Install `app/build/outputs/apk/debug/app-debug.apk`.

Needs JDK 17. The first sync downloads dependencies, so keep the internet on.

## Stack

Kotlin 1.9.24 · AGP 8.3.2 · Gradle 8.4 · Compose BOM 2024.06 · Ktor client (OkHttp + WebSockets) · Koin · DataStore · minSdk 26 · package `com.me.hivvo`.

The server address is `API_BASE` in `app/build.gradle.kts`.

## Features (v1)

Login/register, communities (create / join by invite code), channels, realtime chat over WebSocket,
reactions, edit/delete, @mentions (highlight + suggestions), members and role management,
settings (theme, Arabic/English, accent color, chat background).

Not yet: images, push notifications when the app is closed.
