# Phase 6: Ride Session Controller (Cross-Module Wiring)

## Files created

- `lib/core/ride_session_controller.dart` — orchestrates all 5 domain modules through a single ride session.
- `test/ride_session_controller_test.dart` — unit tests covering the happy path and edge cases.
- `docs/phase6-wiring.md` — this session note.

Package name (from `pubspec.yaml`) is `safarride`, so the module is imported as
`package:safarride/core/ride_session_controller.dart`. It integrates all 5
existing modules without adding any UI or hardcoded network/platform plugins.

## Architecture

### Integration targets

The controller wires together the 5 modules from Phases 1–5:

| Module | Class | Role in session |
|--------|-------|-----------------|
| `lib/rides/ride_state_machine.dart` | `RideStateMachine` | Lifecycle states + offline event queue |
| `lib/dispatch/matching_service.dart` | `MatchingService` | Race-safe driver claim/dispatch arbitration |
| `lib/location/location_streamer.dart` | `LocationStreamer` | Throttled GPS + ring buffer for tunnels/flyovers |
| `lib/payments/ledger_service.dart` | `LedgerService` | Append-only double-entry settlement |
| `lib/security/trust_guard.dart` | `TrustGuard` | GPS spoofing detection + rate limiting + SOS/share payloads |

### Session phases

`SessionPhase` enum: `initialized` → `claimed` → `accepted` → `arrived` → `ongoing` → `completed` → `settled`.

### Happy path (end-to-end)

1. **`initSession()`** — restores or creates the `RideStateMachine` in the `requested` state.
2. **`claimRide(requestId)`** — runs a `driver_claim` rate-limit check via `TrustGuard`, then delegates to `MatchingService.claimRide`. On success, stores the `OfferLease` and advances to `claimed`.
3. **`accept()`** — applies `RideAction.accept` to the state machine (`requested → accepted`). Required before `arrive` because the state machine enforces strict transitions.
4. **`arrive()`** — applies `RideAction.arrive` (`accepted → arrived`).
5. **`startTrip()`** — applies `RideAction.startTrip` (`arrived → ongoing`).
6. **`streamLocation(sample)`** — evaluates the GPS fix via `TrustGuard.evaluateLocationSignal`; if not blocked (mock provider, integrity mismatch, ungraceful teleport), forwards to `LocationStreamer.onSample`. Poor-accuracy fixes within the weak-signal grace window are forwarded but flagged.
7. **`completeTrip()`** — applies `RideAction.completeTrip` (`ongoing → completed`).
8. **`settleLedger(...)`** — posts a balanced double-entry `JournalEntry` (rider debited, driver/platform/cash credited) via `LedgerService.post`. Verifies `sum(debits) == sum(credits)` via `LedgerService.summarizeRide`. Advances to `settled`.

### Cross-module guards

- **Rate-limit before claim:** `checkRateLimit(subjectId, action: 'driver_claim')` runs before `MatchingService.claimRide`. Exceeding the window returns `rateLimited` without consulting the matching service.
- **Trust check before GPS stream:** `evaluateLocationSignal` runs before `LocationStreamer.onSample`. Blocked signals (mock provider, integrity mismatch) are never forwarded to the streamer.
- **Balanced journal before settlement:** `LedgerService.post` rejects unbalanced journals (`sum(debits) != sum(credits)`) with `unbalancedJournal`.

### Result types

- `ClaimStepResult` — wraps `ClaimResult` + optional `RateLimitDecision`; provides `isSuccess`, `isRateLimited`, `isDuplicate`, `isConflict`.
- `GpsStreamResult` — wraps `TrustEvaluation` + optional `SyncResult`; provides `isBlocked`, `wasStreamed`, `wasBuffered`.
- `SettlementResult` — wraps `LedgerPostingResult` + `RideBalanceSummary`; provides `isSuccess`, `isBalanced`.

### Additional operations

- `flushLocationBuffer()` — replays buffered location samples via `LocationStreamer.flushBurst`.
- `reconcileLedger()` — replays pending ledger finalizations via `LedgerService.reconcilePendingFinalizations`.
- `buildSosPayload(...)` / `buildLiveTripSharePayload(...)` — privacy-scoped payload builders delegated to `TrustGuard`.

## Trade-offs

- **State machine integration:** The `MatchingService` guard (`RideStateMachineDispatchGuard`) shares the same `RideStateMachine` instance as the controller, so claim eligibility is always consistent with the ride lifecycle state.
- **Clock consistency:** All time-sensitive operations use the injected `Clock` rather than `DateTime.now()`, ensuring deterministic behavior in tests.
- **Claim idempotency:** The controller relies on the matching service's idempotency key for duplicate claim detection; retrying the same `requestId` returns `alreadyClaimedBySameDriver` without double-charging.
- **Weak-signal grace:** GPS fixes with poor accuracy are forwarded to the streamer (not dropped) but flagged in the `TrustEvaluation`, so genuine riders exiting Karachi tunnels/flyovers are not hard-blocked.
- **No new domain models:** The controller reuses existing models from all 5 modules; no new entities were introduced.

## Edge cases covered

- **Happy path:** `request → claim → accept → arrive → start → stream GPS (3 samples) → complete → settle ledger`; ledger summary verifies `isBalanced == true`, `totalDebitsMinor == totalCreditsMinor`.
- **Duplicate claim:** First claim via matching service succeeds; controller's `claimRide` with same `requestId` returns `alreadyClaimedBySameDriver`; no double-charging (controller `lease` stays null).
- **Weak-signal GPS burst:** Poor-accuracy fix within burst grace window → `decision != block`, sample still forwarded to streamer.
- **Mock provider GPS:** `isMockSuspected: true` → `decision == block`, `reasons` contains `mockProvider`, sample not streamed.
- **Rate-limited claim:** Exhausting the `driver_claim` window → `isRateLimited == true`, `retryAfter > 0`, claim blocked before matching service.
- **SOS payload:** Round-trips through `toJson`/`fromJson`; preserves emergency contacts/vehicle summary; omits `password`/`token`/`otp` keys.
- **Live-trip-share payload:** Round-trips through JSON; explicit `expiresAt`; `isExpired()` respects expiry; omits secrets.

## Verification

```
flutter analyze lib/core/ride_session_controller.dart test/ride_session_controller_test.dart
No issues found!
```

```
flutter test test/ride_session_controller_test.dart
+7: All tests passed!
```

Full suite:

```
flutter test
+96: All tests passed!
```

(26 pre-existing + 16 Phase 1 + 14 Phase 2 + 10 Phase 3 + 10 Phase 4 + 7 Phase 6 + 13 Phase 5 = 96.)

## Guardrails respected

- `android/build/` was not touched.
- `android/app/google-services.json` was not created or committed.
- No hardcoded network or platform plugins; all side effects go through the 5 modules' pluggable contracts.
