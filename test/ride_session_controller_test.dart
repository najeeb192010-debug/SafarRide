import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/core/ride_session_controller.dart';
import 'package:safarride/dispatch/matching_service.dart' as dispatch;
import 'package:safarride/location/location_streamer.dart' as location;
import 'package:safarride/payments/ledger_service.dart' as payments;
import 'package:safarride/rides/ride_state_machine.dart' as rides;
import 'package:safarride/security/trust_guard.dart' as security;

// ============================================================================
// Test doubles (reused patterns from existing phase test files)
// ============================================================================

class InMemoryRideStateStore implements rides.RideStateStore {
  final Map<String, rides.RideSnapshot> _store = {};

  @override
  Future<rides.RideSnapshot?> loadSnapshot(String rideId) async => _store[rideId];

  @override
  Future<void> saveSnapshot(String rideId, rides.RideSnapshot snapshot) async {
    _store[rideId] = snapshot;
  }
}

class FakeRideEventSender implements rides.RideEventSender {
  final List<rides.RideEvent> sent = [];
  bool throwTransient = false;

  @override
  Future<void> sendEvent(rides.RideEvent event) async {
    if (throwTransient) {
      throw rides.TransientSendException('simulated disconnect');
    }
    sent.add(event);
  }
}

class InMemoryDriverGeoIndex implements dispatch.DriverGeoIndex {
  final List<dispatch.DriverCandidate> _candidates = [];

  void add(dispatch.DriverCandidate candidate) => _candidates.add(candidate);

  @override
  Future<List<dispatch.DriverCandidate>> queryNearby({
    required dispatch.GeoPoint center,
    required double radiusKm,
    required String vehicleTier,
    required bool onlineOnly,
  }) async {
    return _candidates.where((c) {
      if (onlineOnly && !c.isOnline) return false;
      if (c.vehicleTier != vehicleTier) return false;
      if (c.location.distanceKmTo(center) > radiusKm) return false;
      return true;
    }).toList();
  }
}

class AtomicInMemoryDispatchLockStore implements dispatch.DispatchLockStore {
  final _states = <String, dispatch.LockState>{};

  @override
  Future<dispatch.LockAcquisition> tryAcquireClaim({
    required String rideId,
    required String driverId,
    required String requestId,
    int? expectedVersion,
  }) async {
    final current = _states[rideId];
    if (current != null &&
        !current.isFree &&
        !current.isExpired &&
        current.ownerDriverId != driverId) {
      return dispatch.LockAcquisition(
        acquired: false,
        fencingToken: current.fencingToken,
        ownerDriverId: current.ownerDriverId,
        requestId: current.requestId,
        reason: 'locked by ${current.ownerDriverId}',
      );
    }
    final newToken = (current?.fencingToken ?? 0) + 1;
    _states[rideId] = dispatch.LockState(
      rideId: rideId,
      ownerDriverId: driverId,
      fencingToken: newToken,
      expiresAt: DateTime.now().add(const Duration(seconds: 30)),
      requestId: requestId,
      version: (current?.version ?? 0) + 1,
    );
    return dispatch.LockAcquisition(
      acquired: true,
      fencingToken: newToken,
      ownerDriverId: driverId,
      requestId: requestId,
    );
  }

  @override
  Future<bool> renewLease({
    required String rideId,
    required String driverId,
    required String leaseId,
    required int expectedFencingToken,
    Duration? extension,
  }) async {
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
  }

  @override
  Future<int> releaseExpiredLease({required String rideId}) async {
    final current = _states[rideId];
    final newToken = (current?.fencingToken ?? 0) + 1;
    _states[rideId] = dispatch.LockState(
      rideId: rideId,
      ownerDriverId: null,
      fencingToken: newToken,
      expiresAt: null,
      requestId: null,
      version: (current?.version ?? 0) + 1,
    );
    return newToken;
  }

  @override
  Future<dispatch.LockState?> getLockState(String rideId) async => _states[rideId];
}

class InMemoryLocationBufferStore implements location.LocationBufferStore {
  List<location.LocationSample> _samples = [];

  @override
  Future<List<location.LocationSample>?> loadBuffer() async =>
      _samples.isEmpty ? null : List<location.LocationSample>.from(_samples);

  @override
  Future<void> saveBuffer(List<location.LocationSample> samples) async {
    _samples = List<location.LocationSample>.from(samples);
  }
}

class FakeLocationTelemetrySink implements location.LocationTelemetrySink {
  final List<location.LocationBatch> sentBatches = [];
  bool throwTransient = false;

  @override
  Future<location.BatchAck> sendBatch(location.LocationBatch batch) async {
    if (throwTransient) {
      throw location.TransientSyncException('simulated disconnect');
    }
    sentBatches.add(batch);
    return location.BatchAck(ok: true, acceptedCount: batch.samples.length);
  }
}

class InMemoryLedgerStore implements payments.LedgerStore {
  final _entries = <payments.JournalEntry>[];
  final _byIdempotency = <String, payments.JournalEntry>{};

  @override
  Future<payments.JournalEntry> appendEntry(payments.JournalEntry entry) async {
    final existing = _byIdempotency[entry.idempotencyKey];
    if (existing != null) return existing;
    final idx = _entries.indexWhere((e) => e.entryId == entry.entryId);
    if (idx >= 0) {
      _entries[idx] = entry;
    } else {
      _entries.add(entry);
    }
    _byIdempotency[entry.idempotencyKey] = entry;
    return entry;
  }

  @override
  Future<payments.JournalEntry?> findByIdempotencyKey(
    String idempotencyKey,
  ) async =>
      _byIdempotency[idempotencyKey];

  @override
  Future<payments.JournalEntry?> findEntryById(String entryId) async {
    try {
      return _entries.firstWhere((e) => e.entryId == entryId);
    } on StateError {
      return null;
    }
  }

  @override
  Future<List<payments.JournalEntry>> listEntriesForRide(String rideId) async =>
      _entries.where((e) => e.rideId == rideId).toList();

  @override
  Future<List<payments.JournalEntry>> listEntriesForAccount(
    String accountId,
  ) async =>
      _entries
          .where((e) => e.lines.any((l) => l.account.accountId == accountId))
          .toList();

  @override
  Future<List<payments.JournalEntry>> loadAllEntries() async =>
      List<payments.JournalEntry>.from(_entries);
}

class FakeServerFinalizationHook implements payments.ServerFinalizationHook {
  final Map<String, String> receipts = {};
  final Set<String> failKeys = {};

  @override
  Future<String> finalizeEntry(payments.JournalEntry entry) async {
    if (failKeys.contains(entry.idempotencyKey)) {
      throw Exception('transient finalization failure');
    }
    final receipt = 'RECEIPT_${entry.entryId}';
    receipts[entry.idempotencyKey] = receipt;
    return receipt;
  }

  void setTransient(String idempotencyKey) => failKeys.add(idempotencyKey);
  void clearTransient(String idempotencyKey) => failKeys.remove(idempotencyKey);
}

class InMemoryRateLimitStore implements security.RateLimitStore {
  final _buckets = <String, security.RateLimitState>{};
  String _key(String subjectId, String action) => '$subjectId:$action';

  @override
  Future<security.RateLimitState> recordAndCheck({
    required String subjectId,
    required String action,
    required DateTime now,
    int maxAttempts = 5,
    Duration? window,
  }) async {
    final k = _key(subjectId, action);
    final existing = _buckets[k];
    final w = window ?? const Duration(minutes: 15);
    security.RateLimitState state;
    if (existing == null || now.difference(existing.windowStart) >= w) {
      state = security.RateLimitState(
        subjectId: subjectId,
        action: action,
        attempts: 1,
        windowStart: now,
        maxAttempts: maxAttempts,
        window: w,
      );
    } else {
      final attempts = existing.attempts + 1;
      DateTime? lockout;
      if (attempts > maxAttempts) lockout = now.add(const Duration(minutes: 30));
      state = existing.copyWith(attempts: attempts, lockoutUntil: lockout);
    }
    _buckets[k] = state;
    return state;
  }

  @override
  Future<void> resetKey(String subjectId, String action) async {
    _buckets.remove(_key(subjectId, action));
  }

  @override
  Future<security.RateLimitState?> loadState(
    String subjectId,
    String action,
  ) async =>
      _buckets[_key(subjectId, action)];
}

class RecordingTrustAuditSink extends security.TrustAuditSink {
  final _events = <Map<String, dynamic>>[];

  @override
  Future<void> logEvent({
    required String subjectId,
    required String rideId,
    required security.TrustDecision decision,
    required security.TrustSeverity severity,
    required List<security.TrustFlagReason> reasons,
    required DateTime occurredAt,
    Map<String, dynamic>? metadata,
  }) async {
    _events.add({
      'subjectId': subjectId,
      'rideId': rideId,
      'decision': decision.name,
      'severity': severity.name,
      'reasons': reasons.map((r) => r.name).toList(),
      'occurredAt': occurredAt.toIso8601String(),
      'metadata': metadata,
    });
  }

  List<Map<String, dynamic>> get events => List<Map<String, dynamic>>.from(_events);
  int get eventCount => _events.length;
}

// ============================================================================
// Helpers
// ============================================================================

dispatch.DriverCandidate driverCandidate({
  required String driverId,
  bool isOnline = true,
  String? activeRideId,
  String vehicleTier = 'Bike',
  double latitude = 24.8610,
  double longitude = 67.0015,
  DateTime? lastSeenAt,
}) {
  final now = lastSeenAt ?? DateTime.now();
  return dispatch.DriverCandidate(
    driverId: driverId,
    location: dispatch.GeoPoint(
      latitude: latitude,
      longitude: longitude,
      timestamp: now,
    ),
    isOnline: isOnline,
    activeRideId: activeRideId,
    vehicleTier: vehicleTier,
    lastSeenAt: now,
  );
}

location.LocationSample locationSample({
  required String driverId,
  String? rideId,
  required String pointId,
  required double latitude,
  required double longitude,
  required int seq,
  DateTime? timestamp,
  double accuracyMeters = 5.0,
  bool isMockSuspected = false,
  location.LocationSource source = location.LocationSource.gps,
}) {
  final ts = timestamp ?? DateTime(2026, 1, 1, 12, 0, 0).add(Duration(seconds: seq));
  return location.LocationSample(
    pointId: pointId,
    rideId: rideId,
    driverId: driverId,
    point: location.GeoPoint(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      timestamp: ts,
      pointId: pointId,
    ),
    source: source,
    isMockSuspected: isMockSuspected,
    seq: seq,
  );
}

void main() {
  group('RideSessionController - happy path', () {
    test('full end-to-end flow: request → claim → arrive → start → stream → complete → settle', () async {
      // --- Setup all modules ---
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_karachi_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locStore = InMemoryLocationBufferStore();
      final locSink = FakeLocationTelemetrySink();
      final clock = location.Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(
          minDistanceMeters: 5.0,
          minInterval: const Duration(seconds: 1),
          ringBufferCapacity: 100,
        ),
        sink: locSink,
        clock: clock,
        store: locStore,
      );

      final ledgerStore = InMemoryLedgerStore();
      final finalizationHook = FakeServerFinalizationHook();
      final ledgerClock = payments.Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final ledger = payments.LedgerService(
        store: ledgerStore,
        finalizationHook: finalizationHook,
        clock: ledgerClock,
      );

      final rateStore = InMemoryRateLimitStore();
      final auditSink = RecordingTrustAuditSink();
      final trustClock = security.Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(
          otpMaxAttemptsPerWindow: 5,
          requestMaxPerWindow: 30,
        ),
        rateLimitStore: rateStore,
        auditSink: auditSink,
        clock: trustClock,
      );

      final controller = RideSessionController(
        rideId: 'ride_karachi_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      // 1. Initialize session (ride → requested)
      await controller.initSession();
      expect(controller.rideState, rides.RideState.requested);
      expect(controller.phase, SessionPhase.initialized);

      // 2. Claim the ride (driver_claim rate limit → matching claim → accept)
      final claimResult = await controller.claimRide(requestId: 'claim_01');
      expect(claimResult.isSuccess, isTrue);
      expect(claimResult.claimResult.outcome, dispatch.ClaimOutcome.claimed);
      expect(claimResult.claimResult.lease, isNotNull);
      expect(controller.lease, isNotNull);
      expect(controller.phase, SessionPhase.claimed);

      // 3. Accept the dispatch (requested → accepted)
      await controller.accept();
      expect(controller.rideState, rides.RideState.accepted);

      // 4. Arrive (accepted → arrived)
      await controller.arrive();
      expect(controller.rideState, rides.RideState.arrived);
      expect(controller.phase, SessionPhase.arrived);

      // 5. Start trip (arrived → ongoing)
      await controller.startTrip();
      expect(controller.rideState, rides.RideState.ongoing);
      expect(controller.phase, SessionPhase.ongoing);

      // 5. Stream GPS samples
      var t = DateTime(2026, 1, 1, 12, 0, 0);
      for (var i = 1; i <= 3; i++) {
        t = t.add(const Duration(seconds: 10));
        final gpsResult = await controller.streamLocation(
          locationSample(
            driverId: 'driver_1',
            rideId: 'ride_karachi_01',
            pointId: 'gps_$i',
            latitude: 24.8607 + i * 0.0001,
            longitude: 67.0011 + i * 0.0001,
            seq: i,
            timestamp: t,
          ),
        );
        expect(gpsResult.isBlocked, isFalse);
        expect(gpsResult.wasStreamed, isTrue);
      }
      expect(controller.streamedSamples, hasLength(3));

      // 6. Complete trip
      await controller.completeTrip();
      expect(controller.rideState, rides.RideState.completed);
      expect(controller.phase, SessionPhase.completed);

      // 7. Settle ledger (balanced journal)
      final settlement = await controller.settleLedger(
        fareMinor: 100000,
        driverPayoutMinor: 80000,
        platformCommissionMinor: 15000,
        cashClearingMinor: 5000,
        currency: 'PKR',
      );
      expect(settlement.isSuccess, isTrue);
      expect(settlement.isBalanced, isTrue);
      expect(controller.phase, SessionPhase.settled);

      // Verify ride summary balances
      final summary = await controller.ledger.summarizeRide('ride_karachi_01', 'PKR');
      expect(summary.isBalanced, isTrue);
      expect(summary.totalDebitsMinor, 100000);
      expect(summary.totalCreditsMinor, 100000);
    });
  });

  group('Edge cases', () {
    test('duplicate claim returns alreadyClaimedBySameDriver without double-charging', () async {
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_dup_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(),
        sink: FakeLocationTelemetrySink(),
        clock: location.Clock.system(),
      );
      final ledger = payments.LedgerService(
        store: InMemoryLedgerStore(),
        finalizationHook: FakeServerFinalizationHook(),
        clock: payments.Clock.system(),
      );
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(),
        rateLimitStore: InMemoryRateLimitStore(),
        auditSink: RecordingTrustAuditSink(),
        clock: security.Clock.system(),
      );

      final controller = RideSessionController(
        rideId: 'ride_dup_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      await controller.initSession();
      expect(controller.rideState, rides.RideState.requested);

      // First claim via matching service directly (to create the lock)
      final directResult = await matching.claimRide(
        dispatch.ClaimCommand(
          rideId: 'ride_dup_01',
          driverId: 'driver_1',
          requestId: 'claim_dup',
        ),
      );
      expect(directResult.outcome, dispatch.ClaimOutcome.claimed);

      // Duplicate claim via controller should be detected
      final duplicate = await controller.claimRide(requestId: 'claim_dup');
      expect(duplicate.isDuplicate, isTrue);
      expect(
        duplicate.claimResult.outcome,
        dispatch.ClaimOutcome.alreadyClaimedBySameDriver,
      );

      // No double-charging: controller's claim was a duplicate, so no lease set
      expect(controller.lease, isNull);
      expect(controller.lastClaim, duplicate.claimResult);
    });

    test('weak-signal GPS burst is not hard-blocked', () async {
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_weak_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locSink = FakeLocationTelemetrySink();
      final clock = location.Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(
          maxAccuracyMeters: 200.0,
          ringBufferCapacity: 100,
        ),
        sink: locSink,
        clock: clock,
      );
      final ledger = payments.LedgerService(
        store: InMemoryLedgerStore(),
        finalizationHook: FakeServerFinalizationHook(),
        clock: payments.Clock.system(),
      );
      final trustClock = security.Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(
          allowWeakSignalGrace: true,
          maxAccuracyMetersForHardBlock: 200.0,
        ),
        rateLimitStore: InMemoryRateLimitStore(),
        auditSink: RecordingTrustAuditSink(),
        clock: trustClock,
      );

      final controller = RideSessionController(
        rideId: 'ride_weak_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      await controller.initSession();

      // Weak signal: poor accuracy within burst grace → flagged for review, NOT blocked
      final weakSignal = locationSample(
        driverId: 'driver_1',
        rideId: 'ride_weak_01',
        pointId: 'weak_1',
        latitude: 24.8610,
        longitude: 67.0015,
        seq: 1,
        accuracyMeters: 500.0, // Poor accuracy
        timestamp: clock.now().add(const Duration(seconds: 30)),
      );

      final gpsResult = await controller.streamLocation(weakSignal);
      expect(gpsResult.isBlocked, isFalse); // Not hard-blocked due to weak-signal grace
      expect(gpsResult.trustEvaluation.decision, isNot(security.TrustDecision.block));
      expect(gpsResult.wasStreamed, isTrue); // Still forwarded to streamer
    });

    test('mock provider GPS is hard-blocked', () async {
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_mock_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(),
        sink: FakeLocationTelemetrySink(),
        clock: location.Clock.system(),
      );
      final ledger = payments.LedgerService(
        store: InMemoryLedgerStore(),
        finalizationHook: FakeServerFinalizationHook(),
        clock: payments.Clock.system(),
      );
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(),
        rateLimitStore: InMemoryRateLimitStore(),
        auditSink: RecordingTrustAuditSink(),
        clock: security.Clock.system(),
      );

      final controller = RideSessionController(
        rideId: 'ride_mock_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      await controller.initSession();

      // Mock provider → hard blocked, not streamed
      final mockSignal = locationSample(
        driverId: 'driver_1',
        rideId: 'ride_mock_01',
        pointId: 'mock_1',
        latitude: 24.8607,
        longitude: 67.0011,
        seq: 1,
        isMockSuspected: true,
        timestamp: DateTime.now(),
      );

      final gpsResult = await controller.streamLocation(mockSignal);
      expect(gpsResult.isBlocked, isTrue);
      expect(gpsResult.trustEvaluation.decision, security.TrustDecision.block);
      expect(
        gpsResult.trustEvaluation.reasons,
        contains(security.TrustFlagReason.mockProvider),
      );
      expect(gpsResult.wasStreamed, isFalse);
    });

    test('SOS payload builds cleanly and omits secrets', () async {
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_sos_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(),
        sink: FakeLocationTelemetrySink(),
        clock: location.Clock.system(),
      );
      final ledger = payments.LedgerService(
        store: InMemoryLedgerStore(),
        finalizationHook: FakeServerFinalizationHook(),
        clock: payments.Clock.system(),
      );
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(),
        rateLimitStore: InMemoryRateLimitStore(),
        auditSink: RecordingTrustAuditSink(),
        clock: security.Clock.system(),
      );

      final controller = RideSessionController(
        rideId: 'ride_sos_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      await controller.initSession();

      final payload = await controller.buildSosPayload(
        alertId: 'SOS_001',
        triggeredByUserId: 'rider_1',
        role: 'rider',
        location: {'latitude': 24.8607, 'longitude': 67.0011},
        triggeredAt: DateTime(2026, 1, 1, 12, 0, 0),
        emergencyContacts: ['+923001234567', '+923007654321'],
        vehicleSummary: {'make': 'Suzuki', 'plate': 'LEA-456'},
        rideStatus: 'ongoing',
        note: 'Medical emergency',
      );

      expect(payload.alertId, 'SOS_001');
      expect(payload.rideId, 'ride_sos_01');
      expect(payload.role, 'rider');
      expect(payload.emergencyContacts, hasLength(2));
      expect(payload.location['latitude'], 24.8607);
      expect(payload.location['longitude'], 67.0011);

      // JSON round-trip
      final json = payload.toJson();
      expect(json.keys, isNot(contains('password')));
      expect(json.keys, isNot(contains('token')));
      expect(json.keys, isNot(contains('otp')));

      final restored = security.SosAlertPayload.fromJson(json);
      expect(restored, payload);
      expect(restored.hashCode, payload.hashCode);

      // Controller retains the last SOS payload
      expect(controller.lastSosPayload, payload);
    });

    test('live-trip-share payload builds with expiry and omits secrets', () async {
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_share_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(),
        sink: FakeLocationTelemetrySink(),
        clock: location.Clock.system(),
      );
      final ledger = payments.LedgerService(
        store: InMemoryLedgerStore(),
        finalizationHook: FakeServerFinalizationHook(),
        clock: payments.Clock.system(),
      );
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(),
        rateLimitStore: InMemoryRateLimitStore(),
        auditSink: RecordingTrustAuditSink(),
        clock: security.Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0)),
      );

      final controller = RideSessionController(
        rideId: 'ride_share_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final expiresAt = now.add(const Duration(hours: 1));

      final payload = controller.buildLiveTripSharePayload(
        shareToken: 'SHARE_abc123',
        currentLocation: {'latitude': 24.8607, 'longitude': 67.0011},
        destinationLabel: 'Clifton',
        etaMinutes: 12,
        expiresAt: expiresAt,
        driverId: 'driver_1',
      );

      expect(payload.shareToken, 'SHARE_abc123');
      expect(payload.rideId, 'ride_share_01');
      expect(payload.riderId, 'rider_1');
      expect(payload.driverId, 'driver_1');
      expect(payload.isExpired(now: now), isFalse);
      expect(payload.isExpired(now: expiresAt.add(const Duration(seconds: 1))), isTrue);

      // JSON round-trip
      final json = payload.toJson();
      expect(json.keys, isNot(contains('password')));
      expect(json.keys, isNot(contains('otp')));

      final restored = security.LiveTripSharePayload.fromJson(json);
      expect(restored, payload);
      expect(restored.hashCode, payload.hashCode);
    });

    test('rate limit blocks claim before matching service', () async {
      final rideStore = InMemoryRideStateStore();
      final rideSender = FakeRideEventSender();
      final rideMachine = rides.RideStateMachine(
        store: rideStore,
        sender: rideSender,
        rideId: 'ride_rl_01',
      );

      final guard = dispatch.RideStateMachineDispatchGuard(rideMachine);
      final geoIndex = InMemoryDriverGeoIndex();
      geoIndex.add(driverCandidate(driverId: 'driver_1'));
      final lockStore = AtomicInMemoryDispatchLockStore();
      final matching = dispatch.MatchingService(
        geoIndex: geoIndex,
        lockStore: lockStore,
        guard: guard,
      );

      final locationStreamer = location.LocationStreamer(
        driverId: 'driver_1',
        config: location.StreamConfig(),
        sink: FakeLocationTelemetrySink(),
        clock: location.Clock.system(),
      );
      final ledger = payments.LedgerService(
        store: InMemoryLedgerStore(),
        finalizationHook: FakeServerFinalizationHook(),
        clock: payments.Clock.system(),
      );
      final rateStore = InMemoryRateLimitStore();
      final trustGuard = security.TrustGuard(
        policy: security.TrustPolicy(
          otpMaxAttemptsPerWindow: 1, // Only 1 attempt allowed
          requestMaxPerWindow: 1,
          otpWindow: const Duration(minutes: 15),
          requestWindow: const Duration(minutes: 15),
        ),
        rateLimitStore: rateStore,
        auditSink: RecordingTrustAuditSink(),
        clock: security.Clock.system(),
      );

      final controller = RideSessionController(
        rideId: 'ride_rl_01',
        riderId: 'rider_1',
        driverId: 'driver_1',
        rideMachine: rideMachine,
        matching: matching,
        locationStreamer: locationStreamer,
        ledger: ledger,
        trustGuard: trustGuard,
      );

      await controller.initSession();

      // First claim succeeds
      final first = await controller.claimRide(requestId: 'rl_1');
      expect(first.isSuccess, isTrue);

      // Second claim is rate-limited (max 1 attempt per window)
      final second = await controller.claimRide(requestId: 'rl_2');
      expect(second.isRateLimited, isTrue);
      expect(second.claimResult.outcome, dispatch.ClaimOutcome.rateLimited);
      expect(second.rateLimitDecision!.retryAfter, greaterThan(0));
    });
  });
}
