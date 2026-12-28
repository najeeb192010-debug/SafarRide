# Track C — Karachi Launch Readiness Checklist

Scope: push notifications (FCM/APNs), SOS alerts, and live-trip share for the
Karachi launch. This checklist is contract-first: it defines what CI and the
release build must guarantee, without committing any secrets, keys, or
`google-services.json` to the repository.

## 1. Signing contract — GitHub Actions secret-based keystore signing

- [ ] The release keystore is **never committed**. `*.jks` and `*.keystore` are
      gitignored (see `.gitignore`); no `key.properties` is checked in.
- [ ] CI provisions the keystore at build time only: decode
      `${{ secrets.ANDROID_KEYSTORE_BASE64 }}` to a runner-only temporary path
      (e.g. `$RUNNER_TEMP/safarride-release.jks`) and delete it after the build
      so no keystore material persists on the runner.
- [ ] `android/app/build.gradle.kts` `signingConfigs.release` reads alias and
      passwords exclusively from environment variables mapped to GitHub secrets:
      `ANDROID_KEY_ALIAS`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`.
      No hardcoded passwords, alias names derived from secrets, or fallback to
      a debug keystore.
- [ ] The build job fails fast when any signing secret is missing rather than
      silently producing an unsigned or debug-signed APK.
- [ ] Artifacts produced by the signing job (APK/AAB, `mapping.txt`) are
      uploaded as GitHub Actions artifacts, not the keystore itself.

## 2. `google-services.json` exclusion

- [ ] `android/app/google-services.json` is gitignored and absent from every
      branch. It is not a template in the repo.
- [ ] CI generates or restores it at build time from the
      `${{ secrets.FIREBASE_CONFIG_JSON }} secret (or downloads it from the
      Firebase console with a short-lived service account), writes it to
      `android/app/google-services.json` just before the Gradle build, and
      removes it afterwards. The secret value is never echoed to logs.
- [ ] No Firebase sender ID, API key, or project number is hardcoded in Dart
      code; the push notification adapter receives configuration only through
      injected constructors (see `lib/data/notifications/push_notification_adapter.dart`).

## 3. R8 / ProGuard hygiene

- [ ] Release builds enable `minifyEnabled true` and `shrinkResources true`.
- [ ] `android/app/proguard-rules.pro` contains keep rules for:
    - Firebase Cloud Messaging (`FirebaseMessagingService`, `FirebaseInstanceId`
      and the Firebase Messaging transitive keeps recommended by Firebase).
    - Model fields serialized by the push adapter and share client
      (`eventId`, `rideId`, `offerId`, `shareToken`, `signature`, `token`,
      `expiresAt`, `maskedNumber`, …) so JSON parsing and token verification
      are not broken by obfuscation.
    - `-keepnames` for all JSON-serialized domain models; `@Keep` annotations
      where reflection is used.
- [ ] Obfuscation does not change push payload parsing, share-token
      signature verification, or masked-phone relay payloads (covered by
      `test/data/track_c_launch_readiness_test.dart`).
- [ ] `mapping.txt` is archived per release build (GitHub Actions artifact or
      release asset) for symbolication of crashes from Karachi devices.

## 4. Staged `arm64-v8a` rollout steps

- [ ] Build the initial Karachi release as an app bundle (or split APKs) with
      `ndk.abiFilters = ['arm64-v8a']` so the first release targets the
      dominant Karachi device architecture.
- [ ] Publish to Google Play **Internal Testing** first; QA on the Karachi
      device profile (e.g. Xperia 1 III) covers Google Sign-In, biometric
      unlock + restart, email reset, and gated OTP flows.
- [ ] Promote through staged production rollout with explicit percentage gates
      and a crash-free-users rate gate at each stage:
    - 10% of users — monitor crashes and ANRs for 24h.
    - 25% — verify SOS delivery and live-trip share delivery metrics.
    - 50% — verify push notification delivery (foreground/background) metrics.
    - 100% — full production release; keep a rollback build (previous version
      code) ready to re-publish immediately.
- [ ] Before each stage increase, confirm no rollback-triggering signal
      (crash rate spike, push delivery failure spike, SOS relay failure spike).

## 5. Pre-flight verification (this PR)

- [ ] `flutter analyze` reports no issues.
- [ ] `flutter test` passes, including the new
      `test/data/track_c_launch_readiness_test.dart` contract tests.
- [ ] A secrets scan over the repository finds no hardcoded keys, tokens,
      sender IDs, or APNs auth keys in `lib/` or `test/`.
- [ ] `lib/core/ride_session_controller.dart`, existing `lib/data/` modules,
      and existing `lib/features/` modules are untouched; Track C adds new
      modules under `lib/data/notifications/` and `lib/data/safety/`.
