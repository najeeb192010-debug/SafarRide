# Phase 1: Ride State Machine

## Files created

- `lib/rides/ride_state_machine.dart` — the ride lifecycle state machine.
- `test/ride_state_machine_test.dart` — unit tests with `InMemoryRideStateStore` and `FakeRideEventSender`.

## Package context

Package name from `pubspec.yaml` is `safarride`, so the machine is imported as
`package:safarride/rides/ride_state_machine.dart`. The `com.example.safarride`
reference in the requirements is the app identifier, not the Dart package name.

## Design

### States and actions

States: `requested`, `accepted`, `arrived`, `ongoing`, `completed`, `cancelled`,
`expired`.

Actions: `accept`, `arrive`, `startTrip`, `completeTrip`, `cancel`, `expire`.

Allowed transitions (strictly enforced via a transition map):

- `requested` --accept--> `accepted`
- `accepted` --arrive--> `arrived`
- `arrived` --startTrip--> `ongoing`
- `ongoing` --completeTrip--> `completed`
- `requested`/`accepted`/`arrived`/`ongoing` --cancel--> `cancelled`
- `requested`/`accepted`/`arrived` --expire--> `expired`

`completed`, `cancelled`, and `expired` are terminal; every action is rejected
in a terminal state, and every action not in the map for the current state is
rejected (`ApplyOutcome.rejected`). Terminal states never regress.

### Idempotency and ordering

- `ApplyOutcome.duplicateIgnored` — an event whose `eventId` is already in
  `processedEventIds` is ignored, even with a newer sequence.
- `ApplyOutcome.outOfOrderIgnored` — an event whose `sequence` is not strictly
  greater than `lastSequence` is ignored.

### Pluggable contracts

- `RideStateStore`: `loadSnapshot(rideId)` / `saveSnapshot(rideId, snapshot)`.
- `RideEventSender`: `sendEvent(event)`; throws (typically `TransientSendException`) on transient failure.

### App-kill recovery

`initRide(initialState: RideState.requested)` loads the persisted
`RideSnapshot` from the store; when nothing is persisted it creates the initial
`requested` snapshot (sequence 0, empty processed ids) and saves it. Every
accepted event is persisted immediately, so a new machine instance after an
app kill resumes exactly from `lastSequence` and `processedEventIds`.

### Offline queue and reconnect replay

`apply` applies the transition locally and persists it, then attempts delivery
through the sender. On delivery failure the event is queued (`ApplyOutcome.queued`)
and local state is already advanced (optimistic).

`flushQueue` replays queued events in ascending sequence order; on the first
transient failure it stops early (`FlushResult.stoppedEarly == true`) and keeps
the failed event plus everything after it in `remaining`; successful sends are
removed from the queue.

### Server reconciliation

`reconcileServerSnapshot(serverSnapshot)` unions the server's
`processedEventIds` into the local set and sets `lastSequence` to
`max(local, server)` — never regressing it. The local `state` is intentionally
left to the local machine; the merged snapshot is persisted and returned.

## Verification

```
flutter analyze lib/rides/ride_state_machine.dart test/ride_state_machine_test.dart
No issues found!
```

```
flutter test test/ride_state_machine_test.dart
...
+16: All tests passed!
```

Full suite: `flutter test` → `+42: All tests passed!` (16 new + 26 pre-existing).

## Test coverage

| Group | What is verified |
|---|---|
| initial state | `initRide` creates `requested`/sequence 0 and persists; restores persisted snapshot |
| full lifecycle | `requested → accepted → arrived → ongoing → completed`; `cancel` mid-trip; `expire`; snapshot + sender delivery asserted |
| terminal states | all actions rejected from `completed`, `cancelled`, `expired` |
| idempotency | duplicate `eventId` → `duplicateIgnored`, state and sequence unchanged |
| monotonic sequence | out-of-order and equal sequences → `outOfOrderIgnored` |
| invalid transitions | e.g. `requested → startTrip`, `accepted → startTrip` → `rejected` |
| offline queue + reconnect | failed deliveries queued; flush stops on transient failure and keeps remaining; retry replays in ascending sequence order and clears queue |
| app-kill recovery | new machine on same store restores state, rejects duplicates/out-of-order, continues from `lastSequence` |
| reconcileServerSnapshot | merges `processedEventIds`; `lastSequence` never regresses; merge persisted |

## Notes

- `RideEvent`/`RideSnapshot` are immutable-style classes with `copyWith`, JSON
  serialization, `==`, and `hashCode`, matching existing codebase conventions
  (e.g. `Ride`, `FareLock` in `lib/models/ride_model.dart`).
- The offline queue is in-memory; it is lost on process death, which is
  acceptable because applied events are already persisted in the snapshot and
  delivery is retried with the same `eventId` (server-side idempotency).
- `apply` before `initRide` throws `StateError`.