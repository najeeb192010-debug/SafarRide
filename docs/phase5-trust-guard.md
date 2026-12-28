# Phase 5: Trust & Safety Guard

## Files created

- `lib/security/trust_guard.dart` — trust evaluation, rate limiting, and SOS/live-trip-share payloads.
- `test/trust_guard_test.dart` — unit tests with `InMemoryRateLimitStore` and `RecordingTrustAuditSink`.
- `docs/phase5-trust-guard.md` — this session note.

Package name (from `pubspec.yaml`) is `safarride`, so the module is imported as
`package:safarride/security/trust_guard.dart`. It follows the conventions
established in phases 1–4 (immutable models, `copyWith`, `toJson`/`fromJson`,
`operator ==`/`hashCode`, injectable `Clock`, pluggable contracts).

## Architecture

### Domain models (immutable: `copyWith`, `toJson`/`fromJson`, `==`/`hashCode`)

- `TrustPolicy` — `maxRealisticSpeedKmh`, `maxAccuracyMetersForHardBlock`,
  `minElapsedSecondsForTeleportCheck`, `maxBurstFlushGraceSeconds`,
  `otpMaxAttemptsPerWindow`, `otpWindow`, `requestMaxPerWindow`,
  `requestWindow`, `cooldownAfterLockout`, `allowWeakSignalGrace`.
- `LocationSignal` — `subjectId`, nullable `rideId`, `latitude`, `longitude`,
  `accuracyMeters`, `timestamp`, `isMockProviderFlag`,
  `isDeveloperOptionsEnabled`, `isSignatureMismatch`, `providerName`.
- `TrustSeverity` enum — `none`, `low`, `medium`, `high`, `critical`.
- `TrustDecision` enum — `allow`, `flagForReview`, `challengeStepUp`,
  `rateLimited`, `block`.
- `TrustFlagReason` enum — `mockProvider`, `teleportJump`, `accuracySpike`,
  `rateLimitExceeded`, `otpBruteForce`, `weakSignalAnomaly`,
  `deviceIntegrityWarning`.
- `TrustEvaluation` — `decision`, `severity`, `reasons`, `computedSpeedKmh`,
  `riskScore` (0..100), `reasonSummary`, `evaluatedAt`; `isBlocked` /
  `requiresStepUp` getters.
- `RateLimitState` — `subjectId`, `action`, `attempts`, `windowStart`,
  `maxAttempts`, `window`, `lockoutUntil`; `isLockedOut(now)` /
  `retryAfterSeconds(now)` / `remaining`.
- `RateLimitDecision` — `allowed`, `remaining`, `retryAfter`, `reason`,
  `isWeakSignalGraceApplied`; `isSuccess` not applicable (use `allowed`).
- `SosAlertPayload` — `alertId`, `rideId`, `triggeredByUserId`, `role`,
  `location`, `triggeredAt`, `emergencyContacts`, `vehicleSummary`,
  `rideStatus`, `note`. No auth secrets/tokens.
- `LiveTripSharePayload` — `shareToken`, `rideId`, `riderId`, nullable
  `driverId`, `currentLocation`, nullable `destinationLabel`, nullable
  `etaMinutes`, `expiresAt`, `isReadOnly`; `isExpired({now})`.

Content-based equality/hashCode is used for maps and lists (Dart `Map.==`/
`List.==`/`hashCode` are identity-based by default), so equal values of
different instances compare equal and share hash codes.

### Pluggable interfaces (contract-first, no hardcoded network/platform plugins)

- `RateLimitStore` — atomic counter/window persistence per subject + action
  bucket: `recordAndCheck(...)`, `resetKey(subjectId, action)`,
  `loadState(subjectId, action)`.
- `TrustAuditSink` — optional append-only security-event hook:
  `logEvent(...)`. `NullTrustAuditSink` is a no-op implementation.
- `Clock` — injectable `DateTime Function() now` (`Clock.system()` /
  `Clock.fixed(...)`) for deterministic tests.

### GPS spoofing & weak-signal-aware jump detection (`TrustGuard.evaluateLocationSignal`)

- Computes Haversine distance and implied speed (km/h) between consecutive
  `LocationSignal` fixes via `haversineKm`.
- Flags impossible teleports (`teleportJump`) when speed >
  `maxRealisticSpeedKmh`, with elevated risk score and `block` decision.
- Weak-signal grace: when `accuracyMeters` >
  `maxAccuracyMetersForHardBlock` and `allowWeakSignalGrace` is set, a
  teleport is downgraded to `flagForReview` (genuine riders exiting Karachi
  tunnels/flyovers are not hard-blocked).
- Mock providers (`isMockProviderFlag`) → `block`, critical severity.
- Signature mismatches (`isSignatureMismatch`) → `challengeStepUp`, high
  severity, `deviceIntegrityReason`.
- Accuracy spikes (`accuracySpike`) and weak-signal anomalies are tracked.

### Rate limiting & OTP brute-force (`TrustGuard.checkRateLimit`)

- Sliding/fixed windows per subject + action: `otp_send`, `otp_verify`,
  `ride_request`, `driver_claim`. Separate buckets isolate OTP attempts from
  ride requests.
- `recordAndCheck` is atomic per bucket; exceeding `maxAttempts` triggers a
  lockout for `cooldownAfterLockout` with a non-null `retryAfter`.
- `resetRateLimit` clears a bucket (e.g. after successful OTP).
- Weak-signal flag (`isWeakSignal`) is recorded on the decision for graceful
  retry-after guidance on flaky mobile data.

### SOS & live-trip-share payload builders

- `buildSosPayload(...)` — validated, privacy-scoped; never includes auth
  secrets or tokens (no `password`/`token`/`otp` keys).
- `buildLiveTripSharePayload(...)` — validated, explicit future `expiresAt`,
  `isReadOnly` default true, `isExpired({now})`.

## Trade-offs

- **Deterministic time:** `Clock` is injected; `RateLimitState.isLockedOut(now)`/
  `retryAfterSeconds(now)` take `now` so tests with `Clock.fixed` are
  deterministic. `SosAlertPayload`/`LiveTripSharePayload` do not hold a clock,
  so `isExpired({now})` requires the caller to pass `now` in tests.
- **Content vs identity equality:** Dart `Map`/`List` equality is
  identity-based, so `TrustEvaluation`, `SosAlertPayload`, and
  `LiveTripSharePayload` use content-based helpers (`_reasonsHashCode`,
  `_mapContentHashCode`, `_listStringHashCode`, `_mapDoubleHashCode`) to
  satisfy the equal-objects-same-hashCode contract.
- **Grace vs security:** Weak-signal grace only downgrades teleports when
  accuracy is poor; good-accuracy impossible jumps are still hard-blocked, so
  genuine tunnel reconnects are protected without opening a spoofing loophole.
- **Single currency/single subject:** Each evaluation is per-subject; ride
  scope is carried on the signal but not enforced as a separate boundary
  (callers can pass the same `subjectId` for all signals of a ride).

## Edge cases covered

- Impossible GPS teleport jump → `teleportJump`, `block`, high severity,
  risk score ≥ 50.
- Genuine weak-signal / post-tunnel reconnect (poor accuracy) → NOT
  hard-blocked (`decision != block`), `flagForReview`, `accuracySpike` +
  `weakSignalAnomaly`.
- Mock provider flag → `mockProvider`, `block`, critical severity, risk ≥ 95.
- Signature mismatch → `deviceIntegrityWarning`, `challengeStepUp`, high
  severity.
- OTP brute-force spam → `rateLimited` with non-null `retryAfter`; lockout
  clears after reset/window.
- Separate buckets isolate `otp_send` from `ride_request` and `driver_claim`.
- SOS payload round-trips through `toJson`/`fromJson`, preserves emergency
  contacts/vehicle summary, omits secrets.
- Live-trip-share payload round-trips, preserves expiry/contacts, `isExpired`
  respects the expiry, past expiry rejected at build time.
- Invalid SOS input (empty IDs, bad role, missing coordinates) →
  `ArgumentError`; invalid live-share expiry (past) → `ArgumentError`.
- `TrustEvaluation`/`RateLimitDecision` value equality and `hashCode`.

## Verification

```
flutter analyze lib/security/trust_guard.dart test/trust_guard_test.dart
No issues found!
```

```
flutter test test/trust_guard_test.dart
+13: All tests passed!
```

Full suite:

```
flutter test
+89: All tests passed!
```

(26 pre-existing + 16 Phase 1 + 14 Phase 2 + 10 Phase 3 + 10 Phase 4 + 13 Phase 5.)

## Guardrails respected

- `android/build/` was not touched.
- `android/app/google-services.json` was not created or committed.
- No hardcoded network or platform plugins; all side effects go through
  `RateLimitStore`, `TrustAuditSink`, and `Clock`.
