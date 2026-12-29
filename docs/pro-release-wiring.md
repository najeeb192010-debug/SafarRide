# Track E — Pro Release Wiring for SafarRide

Scope: production release wiring for the Karachi `arm64-v8a` release. All
secrets, signing material, and Firebase configuration are injected at CI/build
time only — nothing is committed to the repository.

## Files created / modified

- `lib/config/app_env.dart` — `AppEnvironment` enum + `AppEnv` configuration
  resolved from `--dart-define=APP_ENV` / `--dart-define=API_BASE_URL`.
- `test/config/app_env_test.dart` — deterministic unit tests for environment
  parsing, URL validation, and timeout defaults.
- `.github/workflows/safarride-release-arm64.yml` — release ARM64 build job
  with optional secret-backed injection and `if: always()` cleanup.
- `docs/pro-release-wiring.md` — this document.

## 1. GitHub Actions secrets

Configure the following repository secrets (Settings → Secrets and variables →
Actions). None of these values are ever echoed to logs or committed.

| Secret | Purpose |
|--------|---------|
| `ANDROID_KEYSTORE_BASE64` | Base64-encoded release keystore (`.jks` / `.keystore`). |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore store password. |
| `ANDROID_KEY_ALIAS` | Signing key alias. |
| `ANDROID_KEY_PASSWORD` | Signing key password. |
| `ANDROID_GOOGLE_SERVICES_JSON_B64` | Base64-encoded `google-services.json` (Firebase config). |
| `PROD_API_BASE_URL` | Production API base URL (passed as `--dart-define=API_BASE_URL`). |

## 2. Base64 decode and runner-only injection

### `google-services.json` (Firebase)

When `ANDROID_GOOGLE_SERVICES_JSON_B64` is present, CI:

1. Decodes the secret on the runner only:
   ```bash
   printf '%s' "$ANDROID_GOOGLE_SERVICES_JSON_B64" \
     | tr -d '[:space:]' | base64 -d > android/app/google-services.json
   ```
2. Writes it to `android/app/google-services.json` just before the Gradle
   build (the file is gitignored and absent from every branch).
3. Removes it afterwards in a mandatory `if: always()` cleanup step.

The secret value is never echoed to logs. No Firebase sender ID, API key, or
project number is hardcoded in Dart code.

Backward compatible: when the secret is absent (PR/draft runs), the injection
step is skipped and the build proceeds without `google-services.json`.

### Signing keystore

When the signing secrets are present, CI:

1. Decodes `ANDROID_KEYSTORE_BASE64` to a runner-only keystore file
   (`android/app/release-keystore.jks`, mode `600`).
2. Maps `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
   `ANDROID_KEY_PASSWORD` to the Gradle `STORE_PASSWORD` / `KEY_ALIAS` /
   `KEY_PASSWORD` environment variables read by
   `android/app/build.gradle.kts`.
3. Fails fast when any signing secret is missing for a release build — CI does
   not silently fall back to debug signing.

Backward compatible: when secrets are absent (PR/draft runs), signing injection
is skipped.

## 3. Mandatory `if: always()` cleanup

A cleanup step runs `if: always()` (even on failure) and deletes all injected
build-time material so nothing persists on the runner:

- `android/app/google-services.json`
- `android/app/release-keystore.jks` (keystore file)
- `android/key.properties`

Example:
```yaml
- name: Clean up injected build material
  if: always()
  run: |
    rm -f android/app/google-services.json
    rm -f android/app/release-keystore.jks
    rm -f android/key.properties
    echo "Cleaned up injected build material."
```

## 4. Dart defines passed to the release build

The release APK build passes:

```bash
flutter build apk --split-per-abi --release \
  --dart-define=APP_ENV=prod \
  --dart-define=API_BASE_URL=${PROD_API_BASE_URL}
```

`AppEnv.fromDartDefines()` reads these via `String.fromEnvironment` and
enforces production rules (https scheme, non-empty host) at build time.

## 5. Firebase SHA-1 / SHA-256 fingerprint requirements

Before releasing to Karachi devices:

- Register the release signing certificate's SHA-1 and SHA-256 fingerprints
  with the Firebase project (Project settings → Your apps → Android app →
  SHA certificate fingerprints).
- Obtain fingerprints from the runner-only keystore:
  ```bash
  keytool -list -v -keystore android/app/release-keystore.jks \
    -alias "$ANDROID_KEY_ALIAS" -storepass "$ANDROID_KEYSTORE_PASSWORD"
  ```
- Add both fingerprints to the Firebase Android app configuration so FCM and
  Firebase Auth work on the signed release build. Regenerate
  `google-services.json` from the Firebase console whenever the certificate
  changes.

## 6. R8 / ProGuard hygiene

- Release builds enable `minifyEnabled true` and `shrinkResources true`.
- `android/app/proguard-rules.pro` contains keep rules for:
  - Firebase Cloud Messaging (`FirebaseMessagingService`,
    `FirebaseInstanceId`, and Firebase-recommended transitive keeps).
  - Model fields serialized by the push adapter and share client
    (`eventId`, `rideId`, `offerId`, `shareToken`, `signature`, `token`,
    `expiresAt`, `maskedNumber`, …).
  - `-keepnames` for all JSON-serialized domain models; `@Keep` where
    reflection is used.
- Obfuscation does not break push payload parsing, share-token signature
  verification, or masked-phone relay payloads (covered by
  `test/data/track_c_launch_readiness_test.dart`).
- `mapping.txt` is archived per release build (GitHub Actions artifact) for
  crash symbolication from Karachi devices.

## 7. `environment: production` approval gate

The release job targets `environment: production` and requires manual approval
before the build and upload steps run. PR/draft runs do not trigger the
production environment, so no signing or Firebase material is injected and no
release artifact is produced.

## 8. Staged Karachi `arm64-v8a` rollout

The initial Karachi release targets `arm64-v8a` only (`ndk.abiFilters =
['arm64-v8a']`). Promote through staged production rollout with explicit
percentage gates and a crash-free-users rate gate at each stage:

- **10%** of users — monitor crashes and ANRs for 24h.
- **25%** — verify SOS delivery and live-trip share delivery metrics.
- **50%** — verify push notification delivery (foreground/background) metrics.
- **100%** — full production release; keep a rollback build (previous version
  code) ready to re-publish immediately.

Before each stage increase, confirm no rollback-triggering signal
(crash-rate spike, push-delivery failure spike, SOS-relay failure spike).

## 9. Pre-flight verification

- `flutter analyze` reports no issues.
- `flutter test` passes (baseline 138/138 plus new `app_env` tests).
- A secrets scan over the repository finds no hardcoded keys, tokens, sender
  IDs, or APNs auth keys in `lib/` or `test/`.
- `lib/core/ride_session_controller.dart` is untouched.
- `git diff -- lib/core/ride_session_controller.dart` is empty.
