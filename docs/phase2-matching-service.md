# Phase 2: Ride Dispatch & Matching Service

## Files created

- `lib/dispatch/matching_service.dart` — driver matching and claim arbitration service.
- `test/matching_service_test.dart` — unit tests with `InMemoryDriverGeoIndex` and `AtomicInMemoryDispatchLockStore`.

Package name (from `pubspec.yaml`) is `safarride`, so the service is imported as
`package:safarride/dispatch/matching_service.dart`. It integrates with
`lib/rides/ride_state_machine.dart` (Phase 1).

## Architecture

### Domain models (immutable, with `copyWith`, `toJson`/`fromJson`, `==`/`hashCode`)

- `GeoPoint` — latitude/longitude, optional `accuracyMeters`, `timestamp`; Haversine distance helper (`haversineKm`).
- `DriverCandidate` — `driverId`, `location`, `rating`, `acceptanceRate`, nullable `activeRideId`, `isOnline`, `vehicleTier`, `lastSeenAt`; `isUnavailable` getter (offline or busy).
- `DispatchRequest` — `rideId`, `riderId`, `pickup`, `vehicleTier`, `radiusKm`, `expiresAt`, `idempotencyKey`; `isExpired` check.
- `OfferLease` — `leaseId`, `rideId`, `driverId`, `expiresAt`, monotonic `fencedToken`.
- `ClaimOutcome` enum — `claimed`, `alreadyClaimedBySameDriver`, `conflictAlreadyLocked`, `rideNotDispatchable`, `driverUnavailable`, `leaseExpired`, `invalidRequest`.
- `ClaimResult` — `outcome`, nullable `lease`, nullable `lockedDriverId`, nullable `reason`; `isSuccess` getter.
- `ClaimCommand` — `rideId`, `driverId`, `requestId` (idempotency key), nullable `expectedVersion`.
- `LockState`, `LockAcquisition` — lock bookkeeping with monotonic fencing token and version.
- `DispatchPlan`, `OfferWave` — ordered offer waves with per-offer TTL.

### Pluggable contracts (contract-first, no hardcoded network calls)

- `DriverGeoIndex.queryNearby(...)` — returns online candidates within `radiusKm` matching `vehicleTier`; implementations treat stale `lastSeenAt` as unavailable.
- `DispatchLockStore` — atomic claim arbitration:
  - `tryAcquireClaim(...)` — compare-and-set claim; returns fencing token and current owner.
  - `renewLease(...)` — extend a held lease at an expected fencing token.
  - `releaseExpiredLease(...)` — release/takeover, bumping the fencing token.
  - `getLockState(rideId)` — read current lock.
- `RideDispatchGuard` — guards claims against non-dispatchable rides.
  - `PermissiveRideDispatchGuard` — allows all (caller manages state check).
  - `RideStateMachineDispatchGuard` — backs the guard with a Phase 1 `RideStateMachine`; only `requested` rides are dispatchable (terminal/in-progress rejected).

### Candidate scoring & dispatch wave planning

- `CandidateScorer` — deterministic weighted score (distance via Haversine, freshness decay, rating, acceptance rate). `isEligible` filters offline, busy (`activeRideId != null`), stale GPS, wrong tier, and out-of-radius drivers. `rank` returns eligible candidates sorted by score descending.
- `DispatchPlanner` — builds ordered offer waves (`maxWaves`, `candidatesPerWave`, per-wave `offerTimeout`, radius expansion). Returns an `expired` plan when no candidates exist or the request window closed.

### Claim flow (`MatchingService.claimRide`)

1. Validate command → `invalidRequest` if `rideId`/`driverId`/`requestId` empty.
2. Guard check → `rideNotDispatchable` for non-`requested` / terminal rides.
3. Idempotency: same `requestId` already processed → `alreadyClaimedBySameDriver` (same driver) or `conflictAlreadyLocked` (different driver).
4. Optimistic `expectedVersion` mismatch → `conflictAlreadyLocked`.
5. Atomic `tryAcquireClaim` via the lock store:
   - Winner → `claimed` with an `OfferLease` (fencing token from the store).
   - Same driver re-claiming → `alreadyClaimedBySameDriver` (ownership/version not bumped).
   - Competing driver → `conflictAlreadyLocked` (winner's lease never mutated).

`confirmClaim` validates a lease and rejects stale confirms via the fencing token
(`leaseExpired`), so a late confirm from a driver whose lease was taken over is
rejected. `releaseExpiredLease` bumps the fencing token on takeover.

### Race safety

`AtomicInMemoryDispatchLockStore` serializes `tryAcquireClaim` with an async mutex and an injectable latency, so `Future.wait` concurrent claims from multiple drivers yield strictly one `claimed` and the rest `conflictAlreadyLocked` with a single `lockedDriverId`.

## Trade-offs

- **Single-isolate execution:** Dart isolates are single-threaded, so true races require explicit yield points. The lock store injects latency inside the critical section to stress interleaving under `Future.wait`.
- **Optimistic vs pessimistic locking:** The store uses pessimistic serialization (mutex) so only one claim proceeds at a time; `expectedVersion` lets callers detect stale reads outside the critical section.
- **Fencing tokens vs lease ownership:** `releaseExpiredLease` clears the owner and bumps the token; a subsequent claim on a released lock reuses the bumped token (no double bump), while takeover of an expired-but-owned lock bumps again. `confirmClaim` checks the fencing token before ownership so a stale token is rejected as `leaseExpired` even after the owner changes.
- **Offline queue not included:** Unlike the Phase 1 state machine, this phase does not persist a claim queue; delivery/retry is left to the caller via the pluggable lock store and guard.

## Edge cases covered

- Concurrent claims on the same `rideId`: exactly one `claimed`.
- Idempotent retry by the winner: `alreadyClaimedBySameDriver`, no version/fencing bump.
- Competing driver: `conflictAlreadyLocked`, winner's lease untouched.
- Scoring/filtering excludes offline, busy, stale, wrong-tier, and out-of-radius drivers; ranking is deterministic.
- Wave planner honors TTL/timeout and stops after `maxWaves`; empty/no-candidate and expired-request plans are marked `expired`.
- Lease expiry + takeover bumps the fencing token; a delayed/stale confirm from the previous driver returns `leaseExpired`.
- Guard rejects claims on non-`requested` / terminal ride states (`rideNotDispatchable`).
- Invalid commands (empty IDs) return `invalidRequest`.

## Verification

```
flutter analyze lib/dispatch/matching_service.dart test/matching_service_test.dart
No issues found!
```

```
flutter test test/matching_service_test.dart
+14: All tests passed!
```

Full suite:

```
flutter test
+56: All tests passed!
```

(26 pre-existing + 16 Phase 1 state machine + 14 Phase 2 matching service.)

## Guardrails respected

- `android/build/` was not touched.
- `android/app/google-services.json` was not created or committed.
- No hardcoded network calls; all side effects go through `DriverGeoIndex`, `DispatchLockStore`, and `RideDispatchGuard`.
