/// Ride session controller for SafarRide.
///
/// Orchestrates the five ride-domain modules through a single ride session:
///
///   request → claim → arrive → start → stream GPS → complete → settle ledger
///
/// The controller is the wiring layer: it owns call ordering and cross-module
/// guards (rate-limit before claim, trust check before GPS stream, balanced
/// journal before settlement) but delegates all business logic to the
/// underlying services. It introduces no UI and no hardcoded network or
/// platform plugins.
///
/// All domain models are immutable with `copyWith`, `toJson`/`fromJson`,
/// `operator ==` and `hashCode`, matching the conventions of the rides,
/// dispatch, location, payments and security modules.
library;

import '../dispatch/matching_service.dart' as dispatch;
import '../location/location_streamer.dart' as location;
import '../payments/ledger_service.dart';
import '../rides/ride_state_machine.dart';
import '../security/trust_guard.dart';

// ============================================================================
// Session result types
// ============================================================================

/// Phase of a ride session.
enum SessionPhase {
  initialized,
  claimed,
  arrived,
  ongoing,
  completed,
  settled,
}

/// Result of [RideSessionController.claimRide].
class ClaimStepResult {
  final dispatch.ClaimResult claimResult;
  final RateLimitDecision? rateLimitDecision;

  ClaimStepResult({
    required this.claimResult,
    this.rateLimitDecision,
  });

  /// True when the claim was accepted by the matching service.
  bool get isSuccess =>
      claimResult.outcome == dispatch.ClaimOutcome.claimed;

  /// True when the rate limiter rejected the claim before the matching
  /// service was consulted.
  bool get isRateLimited =>
      rateLimitDecision?.allowed == false;

  /// True when the same driver re-claimed with the same idempotency key.
  bool get isDuplicate =>
      claimResult.outcome ==
      dispatch.ClaimOutcome.alreadyClaimedBySameDriver;

  /// True when a competing driver already holds the lock.
  bool get isConflict =>
      claimResult.outcome == dispatch.ClaimOutcome.conflictAlreadyLocked;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ClaimStepResult &&
        other.claimResult == claimResult &&
        other.rateLimitDecision == rateLimitDecision;
  }

  @override
  int get hashCode => Object.hash(claimResult, rateLimitDecision);

  @override
  String toString() =>
      'ClaimStepResult(${claimResult.outcome}, rateLimited=$isRateLimited)';
}

/// Result of [RideSessionController.streamLocation].
class GpsStreamResult {
  final TrustEvaluation trustEvaluation;
  final location.SyncResult? syncResult;
  final location.LocationSample sample;

  GpsStreamResult({
    required this.trustEvaluation,
    this.syncResult,
    required this.sample,
  });

  /// True when the trust guard blocked the sample (no streamer call made).
  bool get isBlocked => trustEvaluation.isBlocked;

  /// True when the sample was handed to the location streamer.
  bool get wasStreamed => syncResult != null;

  /// True when the sample was buffered for later burst replay.
  bool get wasBuffered =>
      syncResult?.outcome == location.SyncOutcome.bufferedOffline;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GpsStreamResult &&
        other.trustEvaluation == trustEvaluation &&
        other.syncResult == syncResult &&
        other.sample == sample;
  }

  @override
  int get hashCode => Object.hash(trustEvaluation, syncResult, sample);

  @override
  String toString() =>
      'GpsStreamResult(${trustEvaluation.decision}, streamed=$wasStreamed)';
}

/// Result of [RideSessionController.settleLedger].
class SettlementResult {
  final LedgerPostingResult postingResult;
  final RideBalanceSummary summary;

  SettlementResult({
    required this.postingResult,
    required this.summary,
  });

  /// True when the ledger entry was posted successfully.
  bool get isSuccess => postingResult.isSuccess;

  /// True when the ride's debits equal its credits.
  bool get isBalanced => summary.isBalanced;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SettlementResult &&
        other.postingResult == postingResult &&
        other.summary == summary;
  }

  @override
  int get hashCode => Object.hash(postingResult, summary);

  @override
  String toString() =>
      'SettlementResult(${postingResult.outcome}, balanced=$isBalanced)';
}

// ============================================================================
// Ride session controller
// ============================================================================

/// Orchestrates a single ride session across all five domain modules.
///
/// The controller sequences the happy path and enforces cross-module guards:
///
///   1. [initSession]        — restore/create ride state machine (`requested`)
///   2. [claimRide]          — rate-limit check → matching claim arbitration
///   3. [arrive]             → state machine `arrive`
///   4. [startTrip]          → state machine `startTrip` (`ongoing`)
///   5. [streamLocation]     — trust check → location streamer (ring buffer)
///   6. [completeTrip]       → state machine `completeTrip` (`completed`)
///   7. [settleLedger]       → balanced double-entry journal → `settled`
///
/// Cross-module guards:
///   * A [driver_claim] rate-limit check runs before the matching service.
///   * A trust evaluation runs before each GPS sample is streamed; blocked
///     signals (mock provider, integrity mismatch) are never forwarded.
///   * Ledger settlement requires a balanced journal (`sum(debits) ==
///     sum(credits)`).
class RideSessionController {
  final String rideId;
  final String riderId;
  final String driverId;

  final RideStateMachine rideMachine;
  final dispatch.MatchingService matching;
  final location.LocationStreamer locationStreamer;
  final LedgerService ledger;
  final TrustGuard trustGuard;

  SessionPhase _phase = SessionPhase.initialized;
  dispatch.OfferLease? _lease;
  dispatch.ClaimResult? _lastClaim;
  final List<location.LocationSample> _streamedSamples = [];
  location.LocationSample? _lastStreamedSample;
  SosAlertPayload? _lastSosPayload;
  String? _lastSettlementEntryId;

  RideSessionController({
    required this.rideId,
    required this.riderId,
    required this.driverId,
    required this.rideMachine,
    required this.matching,
    required this.locationStreamer,
    required this.ledger,
    required this.trustGuard,
  });

  /// Current session phase.
  SessionPhase get phase => _phase;

  /// Whether the ride has been initialized (state machine restored or created).
  bool get isInitialized => _phase != SessionPhase.initialized;

  /// Whether the ride has been claimed (and not yet reset).
  bool get isClaimed =>
      _phase == SessionPhase.claimed ||
      _phase == SessionPhase.arrived ||
      _phase == SessionPhase.ongoing ||
      _phase == SessionPhase.completed ||
      _phase == SessionPhase.settled;

  /// The active lease, if the ride has been claimed.
  dispatch.OfferLease? get lease => _lease;

  /// The last claim result.
  dispatch.ClaimResult? get lastClaim => _lastClaim;

  /// Location samples streamed during the session, in stream order.
  List<location.LocationSample> get streamedSamples =>
      List.unmodifiable(_streamedSamples);

  /// The last SOS payload built, if any.
  SosAlertPayload? get lastSosPayload => _lastSosPayload;

  /// The last ledger settlement entry id, if settled.
  String? get lastSettlementEntryId => _lastSettlementEntryId;

  /// Current ride state machine state.
  RideState get rideState => rideMachine.state;

  // -----------------------------------------------------------------------
  // Happy path
  // -----------------------------------------------------------------------

  /// Initializes the ride session: restores or creates the ride state machine
  /// in the `requested` state. Must be called before [claimRide].
  Future<void> initSession() async {
    await rideMachine.initRide();
    _phase = SessionPhase.initialized;
  }

  /// Claims the ride for [driverId] under [requestId].
  ///
  /// Enforces a rate-limit check on the `driver_claim` action before
  /// delegating to the matching service. On success, stores the lease and
  /// advances the phase to `claimed`.
  Future<ClaimStepResult> claimRide({
    required String requestId,
    DateTime? now,
  }) async {
    final reference = now ?? DateTime.now();

    // Cross-module guard: rate-limit the claim attempt.
    final rateDecision = await trustGuard.checkRateLimit(
      subjectId: driverId,
      action: 'driver_claim',
      now: reference,
    );
    if (!rateDecision.allowed) {
      return ClaimStepResult(
        claimResult: dispatch.ClaimResult(
          outcome: dispatch.ClaimOutcome.rateLimited,
          lockedDriverId: null,
          reason: rateDecision.reason,
        ),
        rateLimitDecision: rateDecision,
      );
    }

    final claimResult = await matching.claimRide(
      dispatch.ClaimCommand(
        rideId: rideId,
        driverId: driverId,
        requestId: requestId,
      ),
    );
    _lastClaim = claimResult;

    if (claimResult.outcome == dispatch.ClaimOutcome.claimed) {
      _lease = claimResult.lease;
      _phase = SessionPhase.claimed;
    }

    return ClaimStepResult(
      claimResult: claimResult,
      rateLimitDecision: rateDecision,
    );
  }

  /// Advances the ride to `accepted` (accept the dispatch offer).
  ///
  /// Required before [arrive] because the state machine enforces
  /// `requested → accept → accepted → arrive`.
  Future<RideState> accept({DateTime? occurredAt}) async {
    final now = occurredAt ?? DateTime.now();
    await rideMachine.apply(
      RideEvent(
        eventId: 'accept_$rideId',
        sequence: rideMachine.lastSequence + 1,
        action: RideAction.accept,
        occurredAt: now,
        actorId: driverId,
      ),
    );
    _phase = SessionPhase.claimed;
    return rideMachine.state;
  }

  /// Advances the ride to `arrived`.
  Future<RideState> arrive({DateTime? occurredAt}) async {
    final now = occurredAt ?? DateTime.now();
    await rideMachine.apply(
      RideEvent(
        eventId: 'arrive_$rideId',
        sequence: rideMachine.lastSequence + 1,
        action: RideAction.arrive,
        occurredAt: now,
        actorId: driverId,
      ),
    );
    _phase = SessionPhase.arrived;
    return rideMachine.state;
  }

  /// Advances the ride to `ongoing` (starts the trip).
  Future<RideState> startTrip({DateTime? occurredAt}) async {
    final now = occurredAt ?? DateTime.now();
    await rideMachine.apply(
      RideEvent(
        eventId: 'startTrip_$rideId',
        sequence: rideMachine.lastSequence + 1,
        action: RideAction.startTrip,
        occurredAt: now,
        actorId: driverId,
      ),
    );
    _phase = SessionPhase.ongoing;
    return rideMachine.state;
  }

  /// Streams a GPS sample after a trust check.
  ///
  /// The signal is evaluated by [TrustGuard]; if blocked (mock provider,
  /// integrity mismatch, or un-graceful teleport), the sample is not forwarded
  /// to the location streamer. Weak-signal anomalies are allowed through but
  /// flagged in the returned [TrustEvaluation]. The last streamed sample is
  /// tracked internally and passed as the previous signal for teleport
  /// detection on the next call.
  Future<GpsStreamResult> streamLocation(
    location.LocationSample sample,
  ) async {
    final previous = _lastStreamedSample != null
        ? LocationSignal(
            subjectId: driverId,
            rideId: _lastStreamedSample!.rideId ?? rideId,
            latitude: _lastStreamedSample!.point.latitude,
            longitude: _lastStreamedSample!.point.longitude,
            accuracyMeters:
                _lastStreamedSample!.point.accuracyMeters ?? 0.0,
            timestamp: _lastStreamedSample!.point.timestamp,
          )
        : null;

    final trustEval = await trustGuard.evaluateLocationSignal(
      LocationSignal(
        subjectId: driverId,
        rideId: sample.rideId ?? rideId,
        latitude: sample.point.latitude,
        longitude: sample.point.longitude,
        accuracyMeters: sample.point.accuracyMeters ?? 0.0,
        timestamp: sample.point.timestamp,
        isMockProviderFlag: sample.isMockSuspected,
        providerName: sample.source.name,
      ),
      previousSignal: previous,
    );

    location.SyncResult? syncResult;
    if (!trustEval.isBlocked) {
      syncResult = await locationStreamer.onSample(sample);
      _lastStreamedSample = sample;
      if (syncResult.outcome == location.SyncOutcome.sent ||
          syncResult.outcome ==
              location.SyncOutcome.bufferedOffline ||
          syncResult.outcome == location.SyncOutcome.partialBurst) {
        _streamedSamples.add(sample);
      }
    }

    return GpsStreamResult(
      trustEvaluation: trustEval,
      syncResult: syncResult,
      sample: sample,
    );
  }

  /// Advances the ride to `completed`.
  Future<RideState> completeTrip({DateTime? occurredAt}) async {
    final now = occurredAt ?? DateTime.now();
    await rideMachine.apply(
      RideEvent(
        eventId: 'completeTrip_$rideId',
        sequence: rideMachine.lastSequence + 1,
        action: RideAction.completeTrip,
        occurredAt: now,
        actorId: driverId,
      ),
    );
    _phase = SessionPhase.completed;
    return rideMachine.state;
  }

  /// Settles the ride ledger with a balanced double-entry journal.
  ///
  /// Debits the rider wallet and credits the driver wallet, platform
  /// commission, and cash clearing so that `sum(debits) == sum(credits)`.
  /// On success, advances the phase to `settled` and returns the posting
  /// result plus a [RideBalanceSummary] for verification.
  Future<SettlementResult> settleLedger({
    required int fareMinor,
    required int driverPayoutMinor,
    required int platformCommissionMinor,
    required int cashClearingMinor,
    String currency = 'PKR',
    String? idempotencyKey,
    String? riderAccountId,
    String? driverAccountId,
    String? platformAccountId,
    String? cashAccountId,
  }) async {
    final entryId = 'SETTLE_$rideId';
    final key = idempotencyKey ?? 'settle_$rideId';

    final riderAcct = AccountRef(
      accountId: riderAccountId ?? 'acct_rider_$rideId',
      ownerId: riderId,
      accountType: 'riderWallet',
    );
    final driverAcct = AccountRef(
      accountId: driverAccountId ?? 'acct_driver_$rideId',
      ownerId: driverId,
      accountType: 'driverWallet',
    );
    final platformAcct = AccountRef(
      accountId: platformAccountId ?? 'acct_platform_$rideId',
      ownerId: 'platform',
      accountType: 'platformCommission',
    );
    final cashAcct = AccountRef(
      accountId: cashAccountId ?? 'acct_cash_$rideId',
      ownerId: 'platform',
      accountType: 'cashClearing',
    );

    // Balanced journal: debits == credits for the same currency.
    final entry = JournalEntry(
      entryId: entryId,
      rideId: rideId,
      idempotencyKey: key,
      entryType: LedgerEntryType.rideFare,
      lines: [
        LedgerLine(
          lineId: 'SETTLE_LINE_DEBIT_RIDER',
          account: riderAcct,
          side: EntrySide.debit,
          amountMinor: fareMinor,
          currency: currency,
          memo: 'Rider fare for $rideId',
        ),
        LedgerLine(
          lineId: 'SETTLE_LINE_CREDIT_DRIVER',
          account: driverAcct,
          side: EntrySide.credit,
          amountMinor: driverPayoutMinor,
          currency: currency,
          memo: 'Driver payout for $rideId',
        ),
        LedgerLine(
          lineId: 'SETTLE_LINE_CREDIT_PLATFORM',
          account: platformAcct,
          side: EntrySide.credit,
          amountMinor: platformCommissionMinor,
          currency: currency,
          memo: 'Platform commission for $rideId',
        ),
        LedgerLine(
          lineId: 'SETTLE_LINE_CREDIT_CASH',
          account: cashAcct,
          side: EntrySide.credit,
          amountMinor: cashClearingMinor,
          currency: currency,
          memo: 'Cash clearing for $rideId',
        ),
      ],
      createdAt: DateTime.now(),
    );

    final postingResult = await ledger.post(entry);
    if (postingResult.isSuccess) {
      _lastSettlementEntryId = entryId;
      _phase = SessionPhase.settled;
    }

    final summary = await ledger.summarizeRide(rideId, currency);

    return SettlementResult(
      postingResult: postingResult,
      summary: summary,
    );
  }

  /// Builds a privacy-scoped SOS alert payload. Never includes auth secrets
  /// or tokens.
  Future<SosAlertPayload> buildSosPayload({
    required String alertId,
    required String triggeredByUserId,
    required String role,
    required Map<String, double> location,
    required DateTime triggeredAt,
    required List<String> emergencyContacts,
    Map<String, dynamic>? vehicleSummary,
    String? rideStatus,
    String? note,
  }) async {
    final payload = trustGuard.buildSosPayload(
      alertId: alertId,
      rideId: rideId,
      triggeredByUserId: triggeredByUserId,
      role: role,
      location: location,
      triggeredAt: triggeredAt,
      emergencyContacts: emergencyContacts,
      vehicleSummary: vehicleSummary,
      rideStatus: rideStatus,
      note: note,
    );
    _lastSosPayload = payload;
    return payload;
  }

  /// Builds a privacy-scoped live-trip-share payload with explicit expiry.
  LiveTripSharePayload buildLiveTripSharePayload({
    required String shareToken,
    required Map<String, double> currentLocation,
    required DateTime expiresAt,
    String? driverId,
    String? destinationLabel,
    int? etaMinutes,
    bool isReadOnly = true,
  }) {
    return trustGuard.buildLiveTripSharePayload(
      shareToken: shareToken,
      rideId: rideId,
      riderId: riderId,
      driverId: driverId,
      currentLocation: currentLocation,
      destinationLabel: destinationLabel,
      etaMinutes: etaMinutes,
      expiresAt: expiresAt,
      isReadOnly: isReadOnly,
    );
  }

  /// Flushes the location streamer's offline buffer once connectivity returns.
  Future<location.SyncResult> flushLocationBuffer() async {
    return locationStreamer.flushBurst();
  }

  /// Reconciles pending ledger finalizations with the server.
  Future<List<JournalEntry>> reconcileLedger() async {
    return ledger.reconcilePendingFinalizations(rideId);
  }
}
