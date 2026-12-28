# Phase 3: Location Streamer

## Files created

- `lib/location/location_streamer.dart` — location streaming, smoothing, and burst sync.
- `test/location_streamer_test.dart` — unit tests with `InMemoryLocationBufferStore` and `FakeLocationTelemetrySink`.
- `docs/phase3-location-streamer.md` — this session note.

Package name (from `pubspec.yaml`) is `safarride`, so the module is imported as
`package:safarride/location/location_streamer.dart`. It aligns with the
`GeoPoint` conventions established in `lib/dispatch/matching_service.dart`
(immutable models, `copyWith`, `toJson`/`fromJson`, `==`/`hashCode`).

## Architecture

### GeoPoint (location domain)

`GeoPoint(latitude, longitude, accuracyMeters?, heading?, speedMps?, timestamp, pointId?)`
with Haversine distance (`distanceKmTo`/`distanceMetersTo`), staleness check,
initial bearing, and JSON/immutable-model conventions. Mirrors the dispatch
module's `GeoPoint` while adding telemetry fields (heading, speed, pointId).

### Domain models

- `StreamConfig` — `minDistanceMeters`, `minInterval`, `maxIdleInterval`,
  `maxAccuracyMeters`, `ringBufferCapacity`, `burstBatchSize`,
  `activeRidePollInterval`, `idlePollInterval`, `interpolationStepMs`.
- `LocationSample` — `pointId`, nullable `rideId`, `driverId`, `point`
  (GeoPoint), `source`, `isMockSuspected`, monotonic `seq`.
- `LocationBatch` — `batchId`, `driverId`, nullable `rideId`, `samples`,
  `createdAt`, `isBurstReplay`.
- `SmoothedPose` — `point`, `bearingDeg`, `speedMps`, `progress`,
  `isExtrapolated`, `updatedAt`.
- `SyncOutcome` enum — `sent`, `bufferedOffline`, `droppedStale`, `throttled`,
  `partialBurst`.
- `SyncResult` — `outcome`, `acceptedCount`, `bufferedCount`,
  `remainingBufferSize`, `reason`.
- `BatchAck` — `ok`, `acceptedCount`, `reason` (sink acknowledgement).
- `TransientSyncException` — thrown by the sink on disconnect.

### Battery-aware profiles

`StreamingProfile.activeTrip` (tight distance/time thresholds, large ring
buffer) vs `StreamingProfile.idleOnline` (coarse thresholds, small buffer,
infrequent heartbeat) — exposed as `StreamConfig` presets.

### Pluggable contracts (contract-first, no hardcoded network/GPS plugins)

- `LocationTelemetrySink.sendBatch(batch)` → `Future<BatchAck>`; throws
  `TransientSyncException` on disconnect.
- `LocationBufferStore` — `loadBuffer` / `saveBuffer` for app-kill recovery of
  unsent tunnel/flyover points.
- `Clock` — injectable `DateTime Function() now` (`Clock.system()` /
  `Clock.fixed(...)`) for deterministic testing.

### LocationStreamer

- `onSample(sample)` — applies distance/time throttling (micro-jitter below
  `minDistanceMeters`/`minInterval` is suppressed unless an idle heartbeat is
  due via `maxIdleInterval`), accuracy filtering (spikes worse than a recent
  fix are `droppedStale`), then buffers in the ring + pending queue and
  attempts to forward. Returns `sent`, `bufferedOffline`, `throttled`,
  `droppedStale`, or `partialBurst`.
- `flushBurst()` — replays buffered samples in ascending `seq` order, in
  bounded batches of `burstBatchSize`, stopping at the first transient failure
  and leaving the unsent tail intact.
- Ring buffer — fixed `ringBufferCapacity`, newest-on-overflow, evicts oldest
  and tracks `droppedCount`.
- `persistBuffer()` / `recoverBuffer()` — optional store-backed app-kill
  recovery.

### Pose smoothing & interpolation (`LocationSmoother`)

- EMA smoothing of position/heading/speed (`alpha`-weighted, heading-aware via
  shortest-path bearing interpolation).
- `samplePoseAt(targetTime)` — linear/bearing interpolation between the last
  two fixes; bounded dead-reckoning extrapolation beyond the last fix capped at
  `extrapolationCap` (markers do not fly off-road during long drops).

## Trade-offs

- **Accepted-count contract:** `BatchAck.acceptedCount` tells the streamer how
  many samples in a batch were durably accepted. A partial ack (`acceptedCount < batch.length`)
  is treated as `partialBurst`: accepted samples are dropped from the pending
  queue and the rest are retried, so acked batches are never duplicated.
- **Transient failure before recording:** the sink throws before mutating any
  state, so a dropped connection never counts as a sent batch; samples stay in
  the pending buffer for `flushBurst`.
- **Single-isolate "racing":** Dart is single-threaded, so true concurrency is
  simulated by injecting latency/yields in the sink; the monotonic `seq` field
  guarantees replay ordering regardless of delivery interleaving.
- **Ring buffer vs pending buffer:** the ring buffer serves the UI/smoothing
  layer (newest N samples) while the pending queue holds unsent samples for
  burst replay; they are separate concerns.
- **Extrapolation cap:** dead-reckoning is intentionally bounded so markers
  freeze at the cap rather than drifting indefinitely during long signal gaps.

## Edge cases covered

- Micro-jitter below distance + time thresholds → `throttled`.
- `maxIdleInterval` elapsed without movement → heartbeat sample forced.
- Accuracy spike worse than a recent fix → `droppedStale`.
- Ring buffer overflow → oldest evicted, newest kept, `droppedCount` incremented.
- Offline (`TransientSyncException`) → samples buffered, nothing sent.
- Reconnect `flushBurst` → ascending `seq` order, bounded batches, buffer drained.
- Partial burst failure → accepted prefix removed, unsent tail retried, no duplication of acked samples.
- App-kill recovery → `recoverBuffer()` reloads unsent samples from the store.
- Interpolation between fixes (position + bearing), capped extrapolation on long gaps, last-fix fallback.

## Verification

```
flutter analyze lib/location/location_streamer.dart test/location_streamer_test.dart
No issues found!
```

```
flutter test test/location_streamer_test.dart
+10: All tests passed!
```

Full suite:

```
flutter test
+66: All tests passed!
```

(26 pre-existing + 16 Phase 1 state machine + 14 Phase 2 matching service + 10 Phase 3 location streamer.)

## Guardrails respected

- `android/build/` was not touched.
- `android/app/google-services.json` was not created or committed.
- No hardcoded network or GPS plugins; all side effects go through
  `LocationTelemetrySink`, `LocationBufferStore`, and `Clock`.
