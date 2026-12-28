import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/core/ride_session_controller.dart';
import 'package:safarride/dispatch/matching_service.dart' as dispatch;
import 'package:safarride/features/driver/driver_dispatch_screen.dart';
import 'package:safarride/features/passenger/passenger_ride_screen.dart';
import 'package:safarride/features/shared/ride_status_banner.dart';
import 'package:safarride/location/location_streamer.dart' as location;
import 'package:safarride/payments/ledger_service.dart' as payments;
import 'package:safarride/rides/ride_state_machine.dart' as rides;
import 'package:safarride/security/trust_guard.dart' as security;

// ============================================================================
// Test doubles
// ============================================================================

class InMemoryRideStateStore implements rides.RideStateStore {
  final Map<String, rides.RideSnapshot> _store = {};

  @override
  Future<rides.RideSnapshot?> loadSnapshot(String rideId) async =>
      _store[rideId];

  @override
  Future<void> saveSnapshot(String rideId, rides.RideSnapshot snapshot) {
    _store[rideId] = snapshot;
    return Future<void>.value();
  }
}

class FakeRideEventSender implements rides.RideEventSender {
  @override
  Future<void> sendEvent(rides.RideEvent event) => Future<void>.value();
}

class _DummyGeoIndex implements dispatch.DriverGeoIndex {
  @override
  Future<List<dispatch.DriverCandidate>> queryNearby({
    required dispatch.GeoPoint center,
    required double radiusKm,
    required String vehicleTier,
    required bool onlineOnly,
  }) =>
      Future<List<dispatch.DriverCandidate>>.value(const <dispatch.DriverCandidate>[]);
}

class _DummyLockStore implements dispatch.DispatchLockStore {
  @override
  Future<dispatch.LockAcquisition> tryAcquireClaim({
    required String rideId,
    required String driverId,
    required String requestId,
    int? expectedVersion,
  }) =>
      Future<dispatch.LockAcquisition>.value(
        const dispatch.LockAcquisition(acquired: false, fencingToken: 0),
      );

  @override
  Future<bool> renewLease({
    required String rideId,
    required String driverId,
    required String leaseId,
    required int expectedFencingToken,
    Duration? extension,
  }) =>
      Future<bool>.value(false);

  @override
  Future<int> releaseExpiredLease({required String rideId}) =>
      Future<int>.value(0);

  @override
  Future<dispatch.LockState?> getLockState(String rideId) =>
      Future<dispatch.LockState?>.value(null);
}

class FakeMatchingService extends dispatch.MatchingService {
  FakeMatchingService()
      : super(
          geoIndex: _DummyGeoIndex(),
          lockStore: _DummyLockStore(),
          guard: dispatch.PermissiveRideDispatchGuard(),
          scorer: const dispatch.CandidateScorer(),
          planner: const dispatch.DispatchPlanner(),
        );

  dispatch.ClaimOutcome outcome = dispatch.ClaimOutcome.claimed;
  String? lockedDriverId;

  @override
  Future<dispatch.ClaimResult> claimRide(dispatch.ClaimCommand command) {
    final lease = outcome == dispatch.ClaimOutcome.claimed
        ? dispatch.OfferLease(
            leaseId: 'LEASE_${command.rideId}_${command.driverId}',
            rideId: command.rideId,
            driverId: command.driverId,
            expiresAt: DateTime.now().add(const Duration(seconds: 30)),
            fencedToken: 1,
          )
        : null;
    return Future<dispatch.ClaimResult>.value(
      dispatch.ClaimResult(
        outcome: outcome,
        lease: lease,
        lockedDriverId: lockedDriverId,
        reason: outcome == dispatch.ClaimOutcome.conflictAlreadyLocked
            ? 'ride already locked by $lockedDriverId'
            : null,
      ),
    );
  }
}

class _DummySink implements location.LocationTelemetrySink {
  @override
  Future<location.BatchAck> sendBatch(location.LocationBatch batch) =>
      Future<location.BatchAck>.value(
        const location.BatchAck(ok: true, acceptedCount: 0),
      );
}

class FakeLocationStreamer extends location.LocationStreamer {
  FakeLocationStreamer()
      : super(
          driverId: 'driver_1',
          config: location.StreamConfig(),
          sink: _DummySink(),
          clock: location.Clock.system(),
        );

  @override
  Future<location.SyncResult> onSample(location.LocationSample sample) =>
      Future<location.SyncResult>.value(
        const location.SyncResult(
          outcome: location.SyncOutcome.sent,
          remainingBufferSize: 0,
        ),
      );
}

class _DummyRateLimitStore implements security.RateLimitStore {
  @override
  Future<security.RateLimitState> recordAndCheck({
    required String subjectId,
    required String action,
    required DateTime now,
    int maxAttempts = 5,
    Duration? window,
  }) =>
      Future<security.RateLimitState>.value(
        security.RateLimitState(
          subjectId: 'subject',
          action: 'action',
          attempts: 0,
          windowStart: DateTime(2026),
          maxAttempts: 5,
          window: Duration(minutes: 1),
        ),
      );

  @override
  Future<void> resetKey(String subjectId, String action) =>
      Future<void>.value();

  @override
  Future<security.RateLimitState?> loadState(
          String subjectId, String action) =>
      Future<security.RateLimitState?>.value(null);
}

class FakeTrustGuard extends security.TrustGuard {
  FakeTrustGuard()
      : super(
          policy: const security.TrustPolicy(),
          rateLimitStore: _DummyRateLimitStore(),
          auditSink: security.NullTrustAuditSink(),
          clock: security.Clock.system(),
        );

  @override
  Future<security.RateLimitDecision> checkRateLimit({
    required String subjectId,
    required String action,
    required DateTime now,
    bool isWeakSignal = false,
  }) =>
      Future<security.RateLimitDecision>.value(
        const security.RateLimitDecision(
          allowed: true,
          remaining: 10,
          retryAfter: 0,
          reason: 'ok',
        ),
      );

  @override
  Future<security.TrustEvaluation> evaluateLocationSignal(
    security.LocationSignal signal, {
    security.LocationSignal? previousSignal,
  }) =>
      Future<security.TrustEvaluation>.value(
        security.TrustEvaluation(
          decision: security.TrustDecision.allow,
          severity: security.TrustSeverity.none,
          reasons: <security.TrustFlagReason>[],
          computedSpeedKmh: 0.0,
          riskScore: 0,
          reasonSummary: 'ok',
          evaluatedAt: DateTime(2026),
        ),
      );
}

class _DummyLedgerStore implements payments.LedgerStore {
  @override
  Future<payments.JournalEntry> appendEntry(payments.JournalEntry entry) =>
      Future<payments.JournalEntry>.value(entry);

  @override
  Future<payments.JournalEntry?> findByIdempotencyKey(
          String idempotencyKey) =>
      Future<payments.JournalEntry?>.value(null);

  @override
  Future<payments.JournalEntry?> findEntryById(String entryId) =>
      Future<payments.JournalEntry?>.value(null);

  @override
  Future<List<payments.JournalEntry>> listEntriesForRide(String rideId) =>
      Future<List<payments.JournalEntry>>.value(const <payments.JournalEntry>[]);

  @override
  Future<List<payments.JournalEntry>> listEntriesForAccount(
          String accountId) =>
      Future<List<payments.JournalEntry>>.value(const <payments.JournalEntry>[]);

  @override
  Future<List<payments.JournalEntry>> loadAllEntries() =>
      Future<List<payments.JournalEntry>>.value(const <payments.JournalEntry>[]);
}

class _DummyFinalizationHook implements payments.ServerFinalizationHook {
  @override
  Future<String> finalizeEntry(payments.JournalEntry entry) =>
      Future<String>.value('receipt');
}

class FakeLedgerService extends payments.LedgerService {
  FakeLedgerService()
      : super(
          store: _DummyLedgerStore(),
          finalizationHook: _DummyFinalizationHook(),
          clock: payments.Clock.system(),
        );

  @override
  Future<payments.LedgerPostingResult> post(payments.JournalEntry entry) =>
      Future<payments.LedgerPostingResult>.value(
        const payments.LedgerPostingResult(
          outcome: payments.LedgerPostingOutcome.posted,
        ),
      );

  @override
  Future<payments.RideBalanceSummary> summarizeRide(
          String rideId, String currency) =>
      Future<payments.RideBalanceSummary>.value(
        const payments.RideBalanceSummary(
          rideId: 'ride_1',
          currency: 'PKR',
          totalDebitsMinor: 1000,
          totalCreditsMinor: 1000,
          isBalanced: true,
          netDriverMinor: 700,
          netRiderMinor: -1000,
          netPlatformMinor: 300,
        ),
      );
}

// ============================================================================
// Controller factory
// ============================================================================

RideSessionController _buildController({
  dispatch.ClaimOutcome claimOutcome = dispatch.ClaimOutcome.claimed,
  String? lockedDriverId,
}) {
  final matching = FakeMatchingService()
    ..outcome = claimOutcome
    ..lockedDriverId = lockedDriverId;
  return RideSessionController(
    rideId: 'ride_1',
    riderId: 'rider_1',
    driverId: 'driver_1',
    rideMachine: rides.RideStateMachine(
      store: InMemoryRideStateStore(),
      sender: FakeRideEventSender(),
      rideId: 'ride_1',
    ),
    matching: matching,
    locationStreamer: FakeLocationStreamer(),
    ledger: FakeLedgerService(),
    trustGuard: FakeTrustGuard(),
  );
}

Widget _shell(Widget screen) => MaterialApp(home: screen);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('idle session', () {
    testWidgets('banner shows idle and screens render without a claimed ride',
        (WidgetTester tester) async {
      final controller = _buildController();
      await controller.initSession();

      await tester.pumpWidget(_shell(RideStatusBanner(controller: controller)));
      expect(
        find.text('Ride session idle — no active ride'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _shell(PassengerRideScreen(controller: controller)),
      );
      expect(find.text('Ride session idle — no active ride'), findsOneWidget);
      expect(find.text('Ride state: requested'), findsOneWidget);
      expect(find.text('Trigger SOS'), findsOneWidget);
      expect(find.text('Share live trip'), findsOneWidget);
      expect(controller.lastSosPayload, isNull);

      await tester.pumpWidget(
        _shell(DriverDispatchScreen(controller: controller)),
      );
      expect(find.text('Ride session idle — no active ride'), findsOneWidget);
      expect(find.text('No active claim for this ride.'), findsOneWidget);
      expect(find.text('Claim ride'), findsOneWidget);
    });
  });

  group('active ride', () {
    testWidgets('banner and screens reflect the ongoing ride snapshot',
        (WidgetTester tester) async {
      final controller = _buildController();
      await controller.initSession();
      await controller.claimRide(requestId: 'req_1');
      await controller.accept();
      await controller.arrive();
      await controller.startTrip();

      expect(controller.phase, SessionPhase.ongoing);
      expect(controller.rideState, rides.RideState.ongoing);
      expect(controller.isClaimed, isTrue);
      expect(controller.lease?.driverId, 'driver_1');

      await tester.pumpWidget(
        _shell(DriverDispatchScreen(controller: controller)),
      );
      expect(find.text('Active ride — ongoing'), findsOneWidget);
      expect(find.textContaining('State: ongoing'), findsOneWidget);
      expect(find.text('Lease held: driver_1'), findsOneWidget);

      await tester.pumpWidget(
        _shell(PassengerRideScreen(controller: controller)),
      );
      expect(find.text('Active ride — ongoing'), findsOneWidget);
      expect(find.text('Ride state: ongoing'), findsOneWidget);
    });
  });

  group('409 conflict banner', () {
    testWidgets('driver screen shows the conflict banner when claim is locked',
        (WidgetTester tester) async {
      final controller = _buildController(
        claimOutcome: dispatch.ClaimOutcome.conflictAlreadyLocked,
        lockedDriverId: 'driver_b',
      );
      await controller.initSession();

      final result = await controller.claimRide(requestId: 'req_1');
      expect(result.isConflict, isTrue);
      expect(controller.lastClaim?.outcome,
          dispatch.ClaimOutcome.conflictAlreadyLocked);

      await tester.pumpWidget(
        _shell(DriverDispatchScreen(controller: controller)),
      );
      expect(find.text('409 Conflict — ride already claimed'), findsOneWidget);
      expect(find.text('Locked by driver_b'), findsOneWidget);
      expect(find.text('Claim ride'), findsOneWidget);
    });
  });

  group('SOS and share action callbacks', () {
    testWidgets('passenger screen invokes SOS and share callbacks',
        (WidgetTester tester) async {
      security.SosAlertPayload? sosPayload;
      security.LiveTripSharePayload? sharePayload;

      final controller = _buildController();
      await controller.initSession();

      await tester.pumpWidget(_shell(
        PassengerRideScreen(
          controller: controller,
          onSosTriggered: (payload) => sosPayload = payload,
          onLiveTripShared: (payload) => sharePayload = payload,
        ),
      ));

      await tester.tap(find.text('Trigger SOS'));
      await tester.pumpAndSettle();

      expect(sosPayload, isNotNull);
      expect(sosPayload!.alertId, 'sos_ride_1');
      expect(sosPayload!.rideId, 'ride_1');
      expect(sosPayload!.triggeredByUserId, 'rider_1');
      expect(sosPayload!.role, 'rider');
      expect(sosPayload!.location['latitude'], 24.8607);
      expect(sosPayload!.location['longitude'], 67.0011);
      expect(controller.lastSosPayload, sosPayload);

      await tester.tap(find.text('Share live trip'));
      await tester.pumpAndSettle();

      expect(sharePayload, isNotNull);
      expect(sharePayload!.shareToken, 'share_ride_1');
      expect(sharePayload!.rideId, 'ride_1');
      expect(sharePayload!.riderId, 'rider_1');
      expect(sharePayload!.driverId, 'driver_1');
      expect(sharePayload!.isReadOnly, isTrue);
    });
  });
}
