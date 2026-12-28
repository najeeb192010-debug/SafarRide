import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/security/trust_guard.dart';

// ============================================================================
// Test doubles
// ============================================================================

/// In-memory [RateLimitStore] supporting per-subject/action buckets and
/// simulated lockout/cooldown for brute-force tests.
class InMemoryRateLimitStore implements RateLimitStore {
  final _buckets = <String, RateLimitState>{};
  String _bucketKey(String subjectId, String action) =>
      '$subjectId:$action';

  @override
  Future<RateLimitState> recordAndCheck({
    required String subjectId,
    required String action,
    required DateTime now,
    int maxAttempts = 5,
    Duration? window,
  }) async {
    final key = _bucketKey(subjectId, action);
    final existing = _buckets[key];
    final effectiveWindow = window ?? const Duration(minutes: 15);

    RateLimitState state;
    if (existing == null || now.difference(existing.windowStart) >= effectiveWindow) {
      // New window.
      state = RateLimitState(
        subjectId: subjectId,
        action: action,
        attempts: 1,
        windowStart: now,
        maxAttempts: maxAttempts,
        window: effectiveWindow,
      );
    } else {
      // Same window: increment attempts.
      final attempts = existing.attempts + 1;
      DateTime? lockoutUntil;
      if (attempts > maxAttempts) {
        lockoutUntil = now.add(const Duration(minutes: 30));
      }
      state = existing.copyWith(
        attempts: attempts,
        lockoutUntil: lockoutUntil,
      );
    }
    _buckets[key] = state;
    return state;
  }

  @override
  Future<void> resetKey(String subjectId, String action) async {
    _buckets.remove(_bucketKey(subjectId, action));
  }

  @override
  Future<RateLimitState?> loadState(String subjectId, String action) async {
    return _buckets[_bucketKey(subjectId, action)];
  }

  int get bucketCount => _buckets.length;
}

/// Recording [TrustAuditSink] that captures security events for assertions.
class RecordingTrustAuditSink extends TrustAuditSink {
  final _events = <Map<String, dynamic>>[];

  @override
  Future<void> logEvent({
    required String subjectId,
    required String rideId,
    required TrustDecision decision,
    required TrustSeverity severity,
    required List<TrustFlagReason> reasons,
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
  void clear() => _events.clear();
}

// ============================================================================
// Helpers
// ============================================================================

const _subject = 'driver_karachi_01';
const _ride = 'ride_karachi_01';

LocationSignal signal({
  required String subjectId,
  String? rideId,
  required double latitude,
  required double longitude,
  required double accuracyMeters,
  required DateTime timestamp,
  bool isMockProviderFlag = false,
  bool isDeveloperOptionsEnabled = false,
  bool isSignatureMismatch = false,
  String? providerName,
}) {
  return LocationSignal(
    subjectId: subjectId,
    rideId: rideId,
    latitude: latitude,
    longitude: longitude,
    accuracyMeters: accuracyMeters,
    timestamp: timestamp,
    isMockProviderFlag: isMockProviderFlag,
    isDeveloperOptionsEnabled: isDeveloperOptionsEnabled,
    isSignatureMismatch: isSignatureMismatch,
    providerName: providerName,
  );
}

TrustPolicy policy({
  double maxRealisticSpeedKmh = 160.0,
  double maxAccuracyMetersForHardBlock = 200.0,
  int minElapsedSecondsForTeleportCheck = 5,
  int maxBurstFlushGraceSeconds = 300,
  int otpMaxAttemptsPerWindow = 5,
  Duration otpWindow = const Duration(minutes: 15),
  int requestMaxPerWindow = 30,
  Duration requestWindow = const Duration(minutes: 1),
  Duration cooldownAfterLockout = const Duration(minutes: 30),
  bool allowWeakSignalGrace = true,
}) {
  return TrustPolicy(
    maxRealisticSpeedKmh: maxRealisticSpeedKmh,
    maxAccuracyMetersForHardBlock: maxAccuracyMetersForHardBlock,
    minElapsedSecondsForTeleportCheck: minElapsedSecondsForTeleportCheck,
    maxBurstFlushGraceSeconds: maxBurstFlushGraceSeconds,
    otpMaxAttemptsPerWindow: otpMaxAttemptsPerWindow,
    otpWindow: otpWindow,
    requestMaxPerWindow: requestMaxPerWindow,
    requestWindow: requestWindow,
    cooldownAfterLockout: cooldownAfterLockout,
    allowWeakSignalGrace: allowWeakSignalGrace,
  );
}

TrustGuard guard({
  required TrustPolicy policy,
  required RateLimitStore rateLimitStore,
  required TrustAuditSink auditSink,
  required Clock clock,
}) {
  return TrustGuard(
    policy: policy,
    rateLimitStore: rateLimitStore,
    auditSink: auditSink,
    clock: clock,
  );
}

void main() {
  group('TrustGuard.evaluateLocationSignal', () {
    test('impossible GPS teleport jump is flagged with teleportJump and elevated risk', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final t1 = t0.add(const Duration(seconds: 30)); // 30s apart

      // Clifton -> DHA, ~12 km in 30s = ~1440 km/h -> impossible.
      final first = signal(
        subjectId: _subject, rideId: _ride,
        latitude: 24.8607, longitude: 67.0011, accuracyMeters: 10.0,
        timestamp: t0,
      );
      final second = signal(
        subjectId: _subject, rideId: _ride,
        latitude: 24.9125, longitude: 67.0732, accuracyMeters: 10.0,
        timestamp: t1,
      );

      final eval1 = await g.evaluateLocationSignal(first);
      expect(eval1.decision, TrustDecision.allow);
      expect(eval1.reasons, isEmpty);

      final eval2 = await g.evaluateLocationSignal(second, previousSignal: first);
      expect(eval2.decision, TrustDecision.block);
      expect(eval2.reasons, contains(TrustFlagReason.teleportJump));
      expect(eval2.computedSpeedKmh, greaterThan(160.0));
      expect(eval2.riskScore, greaterThanOrEqualTo(50));
      expect(eval2.severity, TrustSeverity.high);
    });

    test('genuine weak-signal post-tunnel reconnect is NOT hard-blocked', () async {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final clock = Clock.fixed(now);
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      // Poor accuracy within burst grace window -> downgrade, not block.
      final weak = signal(
        subjectId: _subject, rideId: _ride,
        latitude: 24.8610, longitude: 67.0015, accuracyMeters: 500.0,
        timestamp: now.add(const Duration(seconds: 60)), // within burst grace
      );
      final prev = signal(
        subjectId: _subject, rideId: _ride,
        latitude: 24.8607, longitude: 67.0011, accuracyMeters: 10.0,
        timestamp: now,
      );

      final eval = await g.evaluateLocationSignal(weak, previousSignal: prev);
      expect(eval.decision, isNot(TrustDecision.block));
      expect(eval.decision, isIn([TrustDecision.allow, TrustDecision.flagForReview]));
      expect(eval.reasons, contains(TrustFlagReason.accuracySpike));
    });

    test('mock provider flag triggers mockProvider with block decision', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      final mock = signal(
        subjectId: _subject, rideId: _ride,
        latitude: 24.8607, longitude: 67.0011, accuracyMeters: 10.0,
        timestamp: clock.now(),
        isMockProviderFlag: true,
        providerName: 'com.mock.location',
      );

      final eval = await g.evaluateLocationSignal(mock);
      expect(eval.decision, TrustDecision.block);
      expect(eval.reasons, contains(TrustFlagReason.mockProvider));
      expect(eval.severity, TrustSeverity.critical);
      expect(eval.riskScore, greaterThan(90));
    });

    test('signature mismatch triggers deviceIntegrityWarning with challengeStepUp', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      final sig = signal(
        subjectId: _subject, rideId: _ride,
        latitude: 24.8607, longitude: 67.0011, accuracyMeters: 10.0,
        timestamp: clock.now(),
        isSignatureMismatch: true,
      );

      final eval = await g.evaluateLocationSignal(sig);
      expect(eval.decision, TrustDecision.challengeStepUp);
      expect(eval.reasons, contains(TrustFlagReason.deviceIntegrityWarning));
      expect(eval.severity, TrustSeverity.high);
    });
  });

  group('Rate limiting & OTP brute-force', () {
    test('OTP spam retries trigger rateLimited with non-null retryAfter', () async {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final clock = Clock.fixed(now);
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(
        policy: policy(otpMaxAttemptsPerWindow: 3, otpWindow: const Duration(minutes: 15)),
        rateLimitStore: store,
        auditSink: sink,
        clock: clock,
      );

      // 3 allowed attempts (within max 3).
      for (var i = 1; i <= 3; i++) {
        final decision = await g.checkRateLimit(
          subjectId: _subject, action: 'otp_send', now: clock.now(),
        );
        expect(decision.allowed, isTrue, reason: 'attempt $i');
      }

      // 4th attempt exceeds the window -> rateLimited.
      final blocked = await g.checkRateLimit(
        subjectId: _subject, action: 'otp_send', now: clock.now(),
      );
      expect(blocked.allowed, isFalse);
      expect(blocked.reason, contains('rate limit'));
      expect(blocked.retryAfter, greaterThan(0));
    });

    test('reset after successful OTP clears the bucket', () async {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final clock = Clock.fixed(now);
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(
        policy: policy(otpMaxAttemptsPerWindow: 2, otpWindow: const Duration(minutes: 15)),
        rateLimitStore: store,
        auditSink: sink,
        clock: clock,
      );

      await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      final blocked = await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      expect(blocked.allowed, isFalse);

      await g.resetRateLimit(_subject, 'otp_send');
      final allowed = await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      expect(allowed.allowed, isTrue);
    });

    test('separate buckets isolate OTP attempts from ride requests', () async {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final clock = Clock.fixed(now);
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(
        policy: policy(otpMaxAttemptsPerWindow: 2, requestMaxPerWindow: 10),
        rateLimitStore: store,
        auditSink: sink,
        clock: clock,
      );

      // Exhaust OTP bucket.
      await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      final otpBlocked = await g.checkRateLimit(subjectId: _subject, action: 'otp_send', now: clock.now());
      expect(otpBlocked.allowed, isFalse);

      // Ride request bucket is independent.
      final rideAllowed = await g.checkRateLimit(subjectId: _subject, action: 'ride_request', now: clock.now());
      expect(rideAllowed.allowed, isTrue);
    });

    test('driver_claim uses its own bucket', () async {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final clock = Clock.fixed(now);
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(
        policy: policy(requestMaxPerWindow: 1),
        rateLimitStore: store,
        auditSink: sink,
        clock: clock,
      );

      final first = await g.checkRateLimit(subjectId: _subject, action: 'driver_claim', now: clock.now());
      expect(first.allowed, isTrue);
      final second = await g.checkRateLimit(subjectId: _subject, action: 'driver_claim', now: clock.now());
      expect(second.allowed, isFalse);
    });
  });

  group('SOS & live-trip-share payloads', () {
    test('buildSosPayload serializes cleanly and omits secrets', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      final payload = g.buildSosPayload(
        alertId: 'ALERT_1',
        rideId: _ride,
        triggeredByUserId: 'user_1',
        role: 'rider',
        location: {'latitude': 24.8607, 'longitude': 67.0011},
        triggeredAt: clock.now(),
        emergencyContacts: ['+923001234567', '+923007654321'],
        vehicleSummary: {'make': 'Suzuki', 'plate': 'LEA-456'},
        rideStatus: 'ongoing',
        note: 'Medical emergency',
      );

      final json = payload.toJson();
      expect(json['alertId'], 'ALERT_1');
      expect(json['role'], 'rider');
      expect(json['emergencyContacts'], hasLength(2));
      expect(json['vehicleSummary'], isNotNull);
      // No auth secrets/tokens leaked.
      expect(json.keys, isNot(contains('password')));
      expect(json.keys, isNot(contains('token')));
      expect(json.keys, isNot(contains('otp')));

      // Round-trip.
      final restored = SosAlertPayload.fromJson(json);
      expect(restored, payload);
      expect(restored.hashCode, payload.hashCode);
    });

    test('buildLiveTripSharePayload serializes cleanly with expiry', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      final expiresAt = clock.now().add(const Duration(hours: 1));
      final payload = g.buildLiveTripSharePayload(
        shareToken: 'SHARE_abc123',
        rideId: _ride,
        riderId: 'rider_1',
        driverId: 'driver_1',
        currentLocation: {'latitude': 24.8607, 'longitude': 67.0011},
        destinationLabel: 'Clifton',
        etaMinutes: 12,
        expiresAt: expiresAt,
        isReadOnly: true,
      );

      expect(payload.isExpired(now: clock.now()), isFalse);
      expect(payload.isExpired(now: expiresAt.add(const Duration(seconds: 1))), isTrue);

      final json = payload.toJson();
      expect(json['shareToken'], 'SHARE_abc123');
      expect(json['isReadOnly'], true);
      expect(json['driverId'], 'driver_1');
      // No secrets.
      expect(json.keys, isNot(contains('password')));
      expect(json.keys, isNot(contains('otp')));

      final restored = LiveTripSharePayload.fromJson(json);
      expect(restored, payload);
      expect(restored.hashCode, payload.hashCode);
    });

    test('buildSosPayload rejects invalid input', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      expect(
        () => g.buildSosPayload(
          alertId: '', rideId: _ride, triggeredByUserId: 'u', role: 'rider',
          location: {'latitude': 24.8607, 'longitude': 67.0011},
          triggeredAt: clock.now(), emergencyContacts: ['+923001234567'],
        ),
        throwsArgumentError,
      );

      expect(
        () => g.buildSosPayload(
          alertId: 'A', rideId: _ride, triggeredByUserId: 'u', role: 'invalid',
          location: {'latitude': 24.8607, 'longitude': 67.0011},
          triggeredAt: clock.now(), emergencyContacts: ['+923001234567'],
        ),
        throwsArgumentError,
      );
    });

    test('buildLiveTripSharePayload rejects past expiry', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryRateLimitStore();
      final sink = RecordingTrustAuditSink();
      final g = guard(policy: policy(), rateLimitStore: store, auditSink: sink, clock: clock);

      expect(
        () => g.buildLiveTripSharePayload(
          shareToken: 'S', rideId: _ride, riderId: 'r',
          currentLocation: {'latitude': 24.8607, 'longitude': 67.0011},
          expiresAt: clock.now().subtract(const Duration(seconds: 1)),
        ),
        throwsArgumentError,
      );
    });
  });

  group('TrustEvaluation and RateLimitDecision equality', () {
    test('value equality and hashCode', () {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final e1 = TrustEvaluation(
        decision: TrustDecision.block,
        severity: TrustSeverity.high,
        reasons: [TrustFlagReason.teleportJump],
        computedSpeedKmh: 200.0,
        riskScore: 80,
        reasonSummary: 'teleportJump',
        evaluatedAt: now,
      );
      final e2 = TrustEvaluation(
        decision: TrustDecision.block,
        severity: TrustSeverity.high,
        reasons: [TrustFlagReason.teleportJump],
        computedSpeedKmh: 200.0,
        riskScore: 80,
        reasonSummary: 'teleportJump',
        evaluatedAt: now,
      );
      expect(e1, e2);
      expect(e1.hashCode, e2.hashCode);
      expect(e1.isBlocked, isTrue);
      expect(e1.requiresStepUp, isFalse);

      final d1 = RateLimitDecision(
        allowed: false, remaining: 0, retryAfter: 120, reason: 'rate limit',
      );
      final d2 = RateLimitDecision(
        allowed: false, remaining: 0, retryAfter: 120, reason: 'rate limit',
      );
      expect(d1, d2);
      expect(d1.hashCode, d2.hashCode);
    });
  });
}
