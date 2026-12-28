import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/dispatch/matching_service.dart';

// ============================================================================
// Test doubles
// ============================================================================

/// In-memory [DriverGeoIndex] with optional simulated latency.
class InMemoryDriverGeoIndex implements DriverGeoIndex {
  final List<DriverCandidate> _candidates = <DriverCandidate>[];
  final Duration latency;

  InMemoryDriverGeoIndex({this.latency = Duration.zero});

  void add(DriverCandidate candidate) => _candidates.add(candidate);
  void set(List<DriverCandidate> candidates) {
    _candidates
      ..clear()
      ..addAll(candidates);
  }

  @override
  Future<List<DriverCandidate>> queryNearby({
    required GeoPoint center,
    required double radiusKm,
    required String vehicleTier,
    required bool onlineOnly,
  }) async {
    await Future.delayed(latency);
    return _candidates.where((c) {
      if (onlineOnly && !c.isOnline) return false;
      if (c.vehicleTier != vehicleTier) return false;
      if (c.location.distanceKmTo(center) > radiusKm) return false;
      return true;
    }).toList();
  }
}

/// Simple async mutex used to serialize claim arbitration in tests.
class _AsyncMutex {
  final _waiting = <Completer<void>>[];
  bool _held = false;
  Future<void> acquire() async {
    if (!_held) {
      _held = true;
      return;
    }
    final completer = Completer<void>();
    _waiting.add(completer);
    await completer.future;
    _held = true;
  }

  void release() {
    if (_waiting.isNotEmpty) {
      final completer = _waiting.removeAt(0);
      completer.complete();
    } else {
      _held = false;
    }
  }
}

/// Atomic in-memory [DispatchLockStore] with simulated latency to stress
/// race conditions under [Future.wait].
class AtomicInMemoryDispatchLockStore implements DispatchLockStore {
  final _states = <String, LockState>{};
  final _mutex = _AsyncMutex();
  final Duration latency;

  AtomicInMemoryDispatchLockStore({this.latency = Duration.zero});

  @override
  Future<LockAcquisition> tryAcquireClaim({
    required String rideId,
    required String driverId,
    required String requestId,
    int? expectedVersion,
  }) async {
    await _mutex.acquire();
    try {
      await Future.delayed(latency);
      final current = _states[rideId];
      final now = DateTime.now();

      if (expectedVersion != null &&
          current != null &&
          current.version != expectedVersion) {
        return LockAcquisition(
          acquired: false,
          fencingToken: current.fencingToken,
          ownerDriverId: current.ownerDriverId,
          requestId: current.requestId,
          reason: 'expected version $expectedVersion != current ${current.version}',
        );
      }

      // Free, never claimed, or expired lease => take over.
      // A released lock (owner == null) keeps the fencing token that
      // releaseExpiredLease already bumped; an expired but still-owned lock
      // is taken over by bumping the fencing token.
      if (current == null || current.isFree || current.isExpired) {
        int newToken;
        if (current == null) {
          newToken = 1;
        } else if (current.isFree) {
          newToken = current.fencingToken;
        } else {
          newToken = current.fencingToken + 1;
        }
        final next = LockState(
          rideId: rideId,
          ownerDriverId: driverId,
          fencingToken: newToken,
          expiresAt: now.add(const Duration(seconds: 30)),
          requestId: requestId,
          version: (current?.version ?? 0) + 1,
        );
        _states[rideId] = next;
        return LockAcquisition(
          acquired: true,
          fencingToken: newToken,
          ownerDriverId: driverId,
          requestId: requestId,
        );
      }

      // Held by another driver with a live lease.
      return LockAcquisition(
        acquired: false,
        fencingToken: current.fencingToken,
        ownerDriverId: current.ownerDriverId,
        requestId: current.requestId,
        reason: 'locked by ${current.ownerDriverId}',
      );
    } finally {
      _mutex.release();
    }
  }

  @override
  Future<bool> renewLease({
    required String rideId,
    required String driverId,
    required String leaseId,
    required int expectedFencingToken,
    Duration? extension,
  }) async {
    await _mutex.acquire();
    try {
      await Future.delayed(latency);
      final current = _states[rideId];
      if (current == null ||
          current.ownerDriverId != driverId ||
          current.fencingToken != expectedFencingToken ||
          current.isExpired) {
        return false;
      }
      _states[rideId] = current.copyWith(
        expiresAt: DateTime.now().add(extension ?? const Duration(seconds: 30)),
        fencingToken: current.fencingToken + 1,
        version: current.version + 1,
      );
      return true;
    } finally {
      _mutex.release();
    }
  }

  @override
  Future<int> releaseExpiredLease({required String rideId}) async {
    await _mutex.acquire();
    try {
      await Future.delayed(latency);
      final current = _states[rideId];
      final newToken = (current?.fencingToken ?? 0) + 1;
      _states[rideId] = LockState(
        rideId: rideId,
        ownerDriverId: null,
        fencingToken: newToken,
        expiresAt: null,
        requestId: null,
        version: (current?.version ?? 0) + 1,
      );
      return newToken;
    } finally {
      _mutex.release();
    }
  }

  @override
  Future<LockState?> getLockState(String rideId) async {
    await Future.delayed(latency);
    return _states[rideId];
  }

  int versionOf(String rideId) => _states[rideId]?.version ?? 0;
  int fencingTokenOf(String rideId) => _states[rideId]?.fencingToken ?? 0;
}

/// A configurable [RideDispatchGuard] for unit tests.
class StubRideDispatchGuard extends RideDispatchGuard {
  bool Function(String rideId)? _fn;
  StubRideDispatchGuard([bool Function(String)? fn]) : _fn = fn;

  void set(bool Function(String) fn) => _fn = fn;

  @override
  Future<bool> isDispatchable(String rideId) async {
    if (_fn == null) return true;
    return _fn!(rideId);
  }
}

// ============================================================================
// Helpers
// ============================================================================

final _pickup = GeoPoint(
  latitude: 24.8607,
  longitude: 67.0011,
  timestamp: DateTime.utc(2026, 1, 1, 12, 0, 0),
);

DriverCandidate candidate({
  required String driverId,
  bool isOnline = true,
  String? activeRideId,
  String vehicleTier = 'Bike',
  double latitude = 24.8610,
  double longitude = 67.0015,
  double rating = 4.5,
  double acceptanceRate = 0.9,
  DateTime? lastSeenAt,
}) {
  final seen = lastSeenAt ?? DateTime.now();
  return DriverCandidate(
    driverId: driverId,
    location: GeoPoint(
      latitude: latitude,
      longitude: longitude,
      timestamp: seen,
    ),
    rating: rating,
    acceptanceRate: acceptanceRate,
    activeRideId: activeRideId,
    isOnline: isOnline,
    vehicleTier: vehicleTier,
    lastSeenAt: seen,
  );
}

DispatchRequest request({
  String rideId = 'ride_karachi_01',
  String riderId = 'rider_1',
  String vehicleTier = 'Bike',
  double radiusKm = 5.0,
  DateTime? expiresAt,
  String idempotencyKey = 'req_1',
}) {
  return DispatchRequest(
    rideId: rideId,
    riderId: riderId,
    pickup: _pickup,
    vehicleTier: vehicleTier,
    radiusKm: radiusKm,
    expiresAt: expiresAt ?? DateTime.now().add(const Duration(hours: 1)),
    idempotencyKey: idempotencyKey,
  );
}

ClaimCommand command({
  String rideId = 'ride_karachi_01',
  required String driverId,
  String requestId = 'req_1',
  int? expectedVersion,
}) {
  return ClaimCommand(
    rideId: rideId,
    driverId: driverId,
    requestId: requestId,
    expectedVersion: expectedVersion,
  );
}

MatchingService service({
  required DriverGeoIndex geoIndex,
  required DispatchLockStore lockStore,
  RideDispatchGuard? guard,
  CandidateScorer? scorer,
  DispatchPlanner? planner,
}) {
  return MatchingService(
    geoIndex: geoIndex,
    lockStore: lockStore,
    guard: guard,
    scorer: scorer,
    planner: planner,
  );
}

void main() {
  group('MatchingService.claimRide', () {
    test('concurrent claims: exactly 1 claimed, rest conflict, single lockedDriverId', () async {
      final lockStore = AtomicInMemoryDispatchLockStore(latency: const Duration(milliseconds: 20));
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(candidate(driverId: 'driver_a'));
      geoIndex.add(candidate(driverId: 'driver_b'));
      geoIndex.add(candidate(driverId: 'driver_c'));

      final matching = service(geoIndex: geoIndex, lockStore: lockStore);

      final results = await Future.wait([
        matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a')),
        matching.claimRide(command(driverId: 'driver_b', requestId: 'req_b')),
        matching.claimRide(command(driverId: 'driver_c', requestId: 'req_c')),
      ]);

      final claimed = results.where((r) => r.outcome == ClaimOutcome.claimed).toList();
      final conflicts = results.where((r) => r.outcome == ClaimOutcome.conflictAlreadyLocked).toList();

      expect(claimed, hasLength(1));
      expect(conflicts, hasLength(2));
      expect(results.every((r) => r.lockedDriverId == claimed.first.lockedDriverId), isTrue);
      expect(claimed.first.lease, isNotNull);
      expect(claimed.first.lease!.driverId, claimed.first.lockedDriverId);

      final state = await lockStore.getLockState('ride_karachi_01');
      expect(state!.ownerDriverId, claimed.first.lockedDriverId);
      expect(state.fencingToken, 1);
    });

    test('idempotent retry by winner returns alreadyClaimedBySameDriver, no version bump', () async {
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = service(
        geoIndex: InMemoryDriverGeoIndex(),
        lockStore: lockStore,
      );

      final first = await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a'));
      expect(first.outcome, ClaimOutcome.claimed);
      final versionBefore = lockStore.versionOf('ride_karachi_01');
      final tokenBefore = lockStore.fencingTokenOf('ride_karachi_01');

      // Same driver, same idempotency key.
      final retry = await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a'));
      expect(retry.outcome, ClaimOutcome.alreadyClaimedBySameDriver);
      expect(retry.lockedDriverId, 'driver_a');

      // Same driver, new idempotency key while still holding lease => already claimed by same driver.
      final retry2 = await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a_2'));
      expect(retry2.outcome, ClaimOutcome.alreadyClaimedBySameDriver);

      // Lock ownership / version must not have been bumped by the retries.
      expect(lockStore.versionOf('ride_karachi_01'), versionBefore);
      expect(lockStore.fencingTokenOf('ride_karachi_01'), tokenBefore);

      // A competing driver is locked out.
      final competitor = await matching.claimRide(command(driverId: 'driver_b', requestId: 'req_b'));
      expect(competitor.outcome, ClaimOutcome.conflictAlreadyLocked);
      expect(competitor.lockedDriverId, 'driver_a');
    });

    test('invalid request is rejected', () async {
      final matching = service(
        geoIndex: InMemoryDriverGeoIndex(),
        lockStore: AtomicInMemoryDispatchLockStore(),
      );

      final empty = await matching.claimRide(const ClaimCommand(rideId: '', driverId: 'd', requestId: 'r'));
      expect(empty.outcome, ClaimOutcome.invalidRequest);
    });

    test('guard rejects claims on non-requested / terminal ride states', () async {
      final lockStore = AtomicInMemoryDispatchLockStore();
      final guard = StubRideDispatchGuard();
      final matching = service(
        geoIndex: InMemoryDriverGeoIndex(),
        lockStore: lockStore,
        guard: guard,
      );

      guard.set((rideId) => false);
      final rejected = await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a'));
      expect(rejected.outcome, ClaimOutcome.rideNotDispatchable);
      expect(rejected.lockedDriverId, isNull);

      // No lock was created.
      expect(await lockStore.getLockState('ride_karachi_01'), isNull);

      guard.set((rideId) => true);
      final allowed = await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a'));
      expect(allowed.outcome, ClaimOutcome.claimed);
    });
  });

  group('MatchingService.confirmClaim and lease expiry / fencing', () {
    test('stale confirm after takeover is rejected by fencing token', () async {
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = service(
        geoIndex: InMemoryDriverGeoIndex(),
        lockStore: lockStore,
      );

      // Driver A claims the ride: fencing token = 1.
      final claim = await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a'));
      expect(claim.outcome, ClaimOutcome.claimed);
      expect(claim.lease!.fencedToken, 1);

      // Lease expires / takeover bumps the fencing token to 2.
      final newToken = await matching.releaseExpiredLease('ride_karachi_01');
      expect(newToken, 2);

      // Driver A's late stale confirm with the old token is rejected.
      final stale = await matching.confirmClaim(
        rideId: 'ride_karachi_01',
        driverId: 'driver_a',
        leaseId: claim.lease!.leaseId,
        fencingToken: 1,
      );
      expect(stale.outcome, ClaimOutcome.leaseExpired);

      // Driver B can now take over with the bumped token.
      final take = await matching.claimRide(command(driverId: 'driver_b', requestId: 'req_b'));
      expect(take.outcome, ClaimOutcome.claimed);
      expect(take.lease!.fencedToken, 2);
    });

    test('confirming with a mismatched fencing token returns leaseExpired', () async {
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = service(
        geoIndex: InMemoryDriverGeoIndex(),
        lockStore: lockStore,
      );

      await matching.claimRide(command(driverId: 'driver_a', requestId: 'req_a'));

      final wrong = await matching.confirmClaim(
        rideId: 'ride_karachi_01',
        driverId: 'driver_a',
        leaseId: 'LEASE_whatever',
        fencingToken: 999,
      );
      expect(wrong.outcome, ClaimOutcome.leaseExpired);
    });
  });

  group('CandidateScorer filtering and ranking', () {
    test('excludes offline, busy, stale, wrong-tier, and out-of-radius drivers', () async {
      final now = DateTime.now();
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(candidate(driverId: 'eligible', isOnline: true, vehicleTier: 'Bike', rating: 4.5, acceptanceRate: 0.9, lastSeenAt: now));
      geoIndex.add(candidate(driverId: 'offline', isOnline: false, vehicleTier: 'Bike', rating: 4.9, acceptanceRate: 1.0, lastSeenAt: now));
      geoIndex.add(candidate(driverId: 'busy', isOnline: true, activeRideId: 'ride_other', vehicleTier: 'Bike', rating: 4.9, acceptanceRate: 1.0, lastSeenAt: now));
      geoIndex.add(candidate(driverId: 'stale', isOnline: true, vehicleTier: 'Bike', rating: 4.9, acceptanceRate: 1.0, lastSeenAt: now.subtract(const Duration(hours: 1))));
      geoIndex.add(candidate(driverId: 'wrongTier', isOnline: true, vehicleTier: 'Car', rating: 4.9, acceptanceRate: 1.0, lastSeenAt: now));
      geoIndex.add(candidate(driverId: 'far', isOnline: true, vehicleTier: 'Bike', rating: 4.9, acceptanceRate: 1.0, lastSeenAt: now, latitude: 25.0, longitude: 68.0)); // ~100km away

      final matching = service(
        geoIndex: geoIndex,
        lockStore: AtomicInMemoryDispatchLockStore(),
        scorer: const CandidateScorer(staleThreshold: Duration(minutes: 5)),
      );

      final found = await matching.findCandidates(request(radiusKm: 5.0));
      final ids = found.map((c) => c.driverId).toList();

      expect(ids, equals(['eligible']));
    });

    test('ranks closer, higher-rated drivers first', () async {
      final now = DateTime.now();
      final geoIndex = InMemoryDriverGeoIndex();
      // Farther but higher rated.
      geoIndex.add(candidate(driverId: 'ratedFar', latitude: 24.88, longitude: 67.02, rating: 5.0, acceptanceRate: 0.9, lastSeenAt: now));
      // Closer, lower rated.
      geoIndex.add(candidate(driverId: 'closeLower', latitude: 24.8608, longitude: 67.0012, rating: 3.0, acceptanceRate: 0.5, lastSeenAt: now));

      final matching = service(
        geoIndex: geoIndex,
        lockStore: AtomicInMemoryDispatchLockStore(),
        scorer: const CandidateScorer(distanceWeight: 0.7, ratingWeight: 0.1),
      );

      final found = await matching.findCandidates(request(radiusKm: 5.0));
      expect(found.map((c) => c.driverId), equals(['closeLower', 'ratedFar']));
    });
  });

  group('DispatchPlanner waves and TTL', () {
    test('produces ordered waves and stops after maxWaves', () async {
      final now = DateTime.now();
      final planner = const DispatchPlanner(maxWaves: 2, candidatesPerWave: 1, offerTimeout: Duration(seconds: 30));
      final candidates = [
        candidate(driverId: 'd1', latitude: 24.8608, longitude: 67.0012, lastSeenAt: now),
        candidate(driverId: 'd2', latitude: 24.8609, longitude: 67.0013, lastSeenAt: now),
        candidate(driverId: 'd3', latitude: 24.8610, longitude: 67.0014, lastSeenAt: now),
      ];

      final plan = planner.plan(request(radiusKm: 5.0), candidates, now: now);

      expect(plan.expired, isFalse);
      expect(plan.waves, hasLength(2));
      expect(plan.waves[0].waveIndex, 0);
      expect(plan.waves[0].candidates.map((c) => c.driverId), equals(['d1']));
      expect(plan.waves[1].waveIndex, 1);
      expect(plan.waves[1].candidates.map((c) => c.driverId), equals(['d2']));
      // Each wave's offer window equals the planner TTL.
      expect(plan.waves[0].offerTimeout, const Duration(seconds: 30));
      expect(plan.waves[0].isExpired(now: now), isFalse);
      expect(plan.waves[0].isExpired(now: now.add(const Duration(seconds: 31))), isTrue);

      // Wave 3 (d3) is not planned because maxWaves=2.
      expect(plan.hasActiveWave(now: now.add(const Duration(hours: 1))), isFalse);
    });

    test('returns an expired plan when no candidates exist', () async {
      final planner = const DispatchPlanner(maxWaves: 3);
      final plan = planner.plan(request(radiusKm: 5.0), [], now: DateTime.now());
      expect(plan.expired, isTrue);
      expect(plan.waves, isEmpty);
    });

    test('respects request expiry', () async {
      final planner = const DispatchPlanner(maxWaves: 3);
      final plan = planner.plan(
        request(expiresAt: DateTime.now().subtract(const Duration(seconds: 1))),
        [candidate(driverId: 'd1', lastSeenAt: DateTime.now())],
        now: DateTime.now(),
      );
      expect(plan.expired, isTrue);
    });
  });

  group('MatchingService.findCandidates and planDispatch integration', () {
    test('findCandidates applies geo index, tier, and staleness filters', () async {
      final now = DateTime.now();
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(candidate(driverId: 'nearBike', vehicleTier: 'Bike', lastSeenAt: now));
      geoIndex.add(candidate(driverId: 'farBike', vehicleTier: 'Bike', lastSeenAt: now, latitude: 24.9, longitude: 67.1));
      geoIndex.add(candidate(driverId: 'nearCar', vehicleTier: 'Car', lastSeenAt: now));

      final matching = service(
        geoIndex: geoIndex,
        lockStore: AtomicInMemoryDispatchLockStore(),
        scorer: const CandidateScorer(),
      );

      // Radius 5 km excludes the far driver and the wrong tier.
      final found = await matching.findCandidates(request(radiusKm: 5.0));
      expect(found.map((c) => c.driverId), equals(['nearBike']));
    });

    test('planDispatch mirrors findCandidates and sets wave TTL', () async {
      final now = DateTime.now();
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(candidate(driverId: 'd1', lastSeenAt: now));
      final matching = service(
        geoIndex: geoIndex,
        lockStore: AtomicInMemoryDispatchLockStore(),
        planner: const DispatchPlanner(offerTimeout: Duration(seconds: 45)),
      );

      final plan = await matching.planDispatch(request(radiusKm: 5.0), now: now);
      expect(plan.expired, isFalse);
      expect(plan.waves, hasLength(1));
      expect(plan.waves[0].offerTimeout, const Duration(seconds: 45));
      expect(plan.waves[0].nextCandidate?.driverId, 'd1');
    });
  });

  group('ClaimOutcome and ClaimResult equality', () {
    test('ClaimResult value equality and isSuccess', () {
      final lease = OfferLease(
        leaseId: 'LEASE_1',
        rideId: 'ride_1',
        driverId: 'driver_a',
        expiresAt: DateTime.now().add(const Duration(seconds: 30)),
        fencedToken: 1,
      );
      final a = ClaimResult(outcome: ClaimOutcome.claimed, lease: lease, lockedDriverId: 'driver_a');
      final b = ClaimResult(outcome: ClaimOutcome.claimed, lease: lease, lockedDriverId: 'driver_a');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.isSuccess, isTrue);

      final c = ClaimResult(outcome: ClaimOutcome.conflictAlreadyLocked, lockedDriverId: 'driver_b');
      expect(c.isSuccess, isFalse);
      expect(a, isNot(equals(c)));
    });
  });
}
