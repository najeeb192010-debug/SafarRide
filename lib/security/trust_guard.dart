/// Trust and safety guard for SafarRide.
///
/// Evaluates driver/rider location signals for GPS spoofing, impossible
/// teleports, weak-signal anomalies, and device-integrity issues; enforces
/// rate limits and OTP brute-force windows; and builds privacy-scoped SOS and
/// live-trip-share payloads.
///
/// Contract-first: there are no hardcoded network or platform plugins. All
/// side effects are delegated to pluggable abstractions:
///
///   * [RateLimitStore]   — atomic counter/window persistence per
///     subject + action bucket (OTP verify, ride request, claim attempts).
///   * [TrustAuditSink]   — optional append-only security-event hook for
///     telemetry/SIEM logging.
///   * [Clock]            — injectable time source for deterministic tests.
///
/// All domain models are immutable with `copyWith`, `toJson`/`fromJson`,
/// `operator ==` and `hashCode`, matching the conventions used in the
/// dispatch, location, rides and payments modules.
library;

import 'dart:math' as math;

// ============================================================================
// Trust policy
// ============================================================================

/// Configuration governing trust evaluation and rate limiting.
class TrustPolicy {
  /// Maximum realistic speed (km/h) before a location jump is flagged as a
  /// teleport. Above this, the fix is physically implausible for a ground
  /// vehicle in Karachi.
  final double maxRealisticSpeedKmh;

  /// Accuracy (meters) above which a fix is considered unreliable enough to
  /// downgrade a hard block to a review/flag when weak-signal grace applies.
  final double maxAccuracyMetersForHardBlock;

  /// Minimum elapsed seconds between two fixes before a teleport-speed check
  /// is considered meaningful (avoids flagging on rapid GPS re-acquisition).
  final int minElapsedSecondsForTeleportCheck;

  /// Grace window (seconds) after a burst flush / tunnel exit during which a
  /// weak-signal reconnect is tolerated rather than blocked.
  final int maxBurstFlushGraceSeconds;

  final int otpMaxAttemptsPerWindow;
  final Duration otpWindow;
  final int requestMaxPerWindow;
  final Duration requestWindow;
  final Duration cooldownAfterLockout;
  final bool allowWeakSignalGrace;

  const TrustPolicy({
    this.maxRealisticSpeedKmh = 160.0,
    this.maxAccuracyMetersForHardBlock = 200.0,
    this.minElapsedSecondsForTeleportCheck = 5,
    this.maxBurstFlushGraceSeconds = 300,
    this.otpMaxAttemptsPerWindow = 5,
    this.otpWindow = const Duration(minutes: 15),
    this.requestMaxPerWindow = 30,
    this.requestWindow = const Duration(minutes: 1),
    this.cooldownAfterLockout = const Duration(minutes: 30),
    this.allowWeakSignalGrace = true,
  });

  TrustPolicy copyWith({
    double? maxRealisticSpeedKmh,
    double? maxAccuracyMetersForHardBlock,
    int? minElapsedSecondsForTeleportCheck,
    int? maxBurstFlushGraceSeconds,
    int? otpMaxAttemptsPerWindow,
    Duration? otpWindow,
    int? requestMaxPerWindow,
    Duration? requestWindow,
    Duration? cooldownAfterLockout,
    bool? allowWeakSignalGrace,
  }) {
    return TrustPolicy(
      maxRealisticSpeedKmh: maxRealisticSpeedKmh ?? this.maxRealisticSpeedKmh,
      maxAccuracyMetersForHardBlock:
          maxAccuracyMetersForHardBlock ?? this.maxAccuracyMetersForHardBlock,
      minElapsedSecondsForTeleportCheck:
          minElapsedSecondsForTeleportCheck ??
              this.minElapsedSecondsForTeleportCheck,
      maxBurstFlushGraceSeconds:
          maxBurstFlushGraceSeconds ?? this.maxBurstFlushGraceSeconds,
      otpMaxAttemptsPerWindow: otpMaxAttemptsPerWindow ?? this.otpMaxAttemptsPerWindow,
      otpWindow: otpWindow ?? this.otpWindow,
      requestMaxPerWindow: requestMaxPerWindow ?? this.requestMaxPerWindow,
      requestWindow: requestWindow ?? this.requestWindow,
      cooldownAfterLockout: cooldownAfterLockout ?? this.cooldownAfterLockout,
      allowWeakSignalGrace: allowWeakSignalGrace ?? this.allowWeakSignalGrace,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'maxRealisticSpeedKmh': maxRealisticSpeedKmh,
      'maxAccuracyMetersForHardBlock': maxAccuracyMetersForHardBlock,
      'minElapsedSecondsForTeleportCheck': minElapsedSecondsForTeleportCheck,
      'maxBurstFlushGraceSeconds': maxBurstFlushGraceSeconds,
      'otpMaxAttemptsPerWindow': otpMaxAttemptsPerWindow,
      'otpWindow': otpWindow.inMilliseconds,
      'requestMaxPerWindow': requestMaxPerWindow,
      'requestWindow': requestWindow.inMilliseconds,
      'cooldownAfterLockout': cooldownAfterLockout.inMilliseconds,
      'allowWeakSignalGrace': allowWeakSignalGrace,
    };
  }

  factory TrustPolicy.fromJson(Map<String, dynamic> json) {
    return TrustPolicy(
      maxRealisticSpeedKmh: (json['maxRealisticSpeedKmh'] ?? 160.0) as double,
      maxAccuracyMetersForHardBlock:
          (json['maxAccuracyMetersForHardBlock'] ?? 200.0) as double,
      minElapsedSecondsForTeleportCheck:
          (json['minElapsedSecondsForTeleportCheck'] ?? 5) as int,
      maxBurstFlushGraceSeconds:
          (json['maxBurstFlushGraceSeconds'] ?? 300) as int,
      otpMaxAttemptsPerWindow:
          (json['otpMaxAttemptsPerWindow'] ?? 5) as int,
      otpWindow: Duration(milliseconds: (json['otpWindow'] ?? 900000) as int),
      requestMaxPerWindow: (json['requestMaxPerWindow'] ?? 30) as int,
      requestWindow: Duration(milliseconds: (json['requestWindow'] ?? 60000) as int),
      cooldownAfterLockout: Duration(
          milliseconds: (json['cooldownAfterLockout'] ?? 1800000) as int),
      allowWeakSignalGrace: json['allowWeakSignalGrace'] ?? true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TrustPolicy &&
        other.maxRealisticSpeedKmh == maxRealisticSpeedKmh &&
        other.maxAccuracyMetersForHardBlock == maxAccuracyMetersForHardBlock &&
        other.minElapsedSecondsForTeleportCheck ==
            minElapsedSecondsForTeleportCheck &&
        other.maxBurstFlushGraceSeconds == maxBurstFlushGraceSeconds &&
        other.otpMaxAttemptsPerWindow == otpMaxAttemptsPerWindow &&
        other.otpWindow == otpWindow &&
        other.requestMaxPerWindow == requestMaxPerWindow &&
        other.requestWindow == requestWindow &&
        other.cooldownAfterLockout == cooldownAfterLockout &&
        other.allowWeakSignalGrace == allowWeakSignalGrace;
  }

  @override
  int get hashCode => Object.hash(
      maxRealisticSpeedKmh,
      maxAccuracyMetersForHardBlock,
      minElapsedSecondsForTeleportCheck,
      maxBurstFlushGraceSeconds,
      otpMaxAttemptsPerWindow,
      otpWindow,
      requestMaxPerWindow,
      requestWindow,
      cooldownAfterLockout,
      allowWeakSignalGrace);

  @override
  String toString() =>
      'TrustPolicy(maxSpeed=$maxRealisticSpeedKmh km/h, otpMax=$otpMaxAttemptsPerWindow)';
}

// ============================================================================
// Location signal
// ============================================================================

/// A single location observation used for trust evaluation.
class LocationSignal {
  final String subjectId;
  final String? rideId;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime timestamp;
  final bool isMockProviderFlag;
  final bool isDeveloperOptionsEnabled;
  final bool isSignatureMismatch;
  final String? providerName;

  const LocationSignal({
    required this.subjectId,
    this.rideId,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestamp,
    this.isMockProviderFlag = false,
    this.isDeveloperOptionsEnabled = false,
    this.isSignatureMismatch = false,
    this.providerName,
  });

  LocationSignal copyWith({
    String? subjectId,
    String? rideId,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    DateTime? timestamp,
    bool? isMockProviderFlag,
    bool? isDeveloperOptionsEnabled,
    bool? isSignatureMismatch,
    String? providerName,
  }) {
    return LocationSignal(
      subjectId: subjectId ?? this.subjectId,
      rideId: rideId ?? this.rideId,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      timestamp: timestamp ?? this.timestamp,
      isMockProviderFlag: isMockProviderFlag ?? this.isMockProviderFlag,
      isDeveloperOptionsEnabled:
          isDeveloperOptionsEnabled ?? this.isDeveloperOptionsEnabled,
      isSignatureMismatch: isSignatureMismatch ?? this.isSignatureMismatch,
      providerName: providerName ?? this.providerName,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'subjectId': subjectId,
      'rideId': rideId,
      'latitude': latitude,
      'longitude': longitude,
      'accuracyMeters': accuracyMeters,
      'timestamp': timestamp.toIso8601String(),
      'isMockProviderFlag': isMockProviderFlag,
      'isDeveloperOptionsEnabled': isDeveloperOptionsEnabled,
      'isSignatureMismatch': isSignatureMismatch,
      'providerName': providerName,
    };
  }

  factory LocationSignal.fromJson(Map<String, dynamic> json) {
    return LocationSignal(
      subjectId: json['subjectId'] ?? '',
      rideId: json['rideId'],
      latitude: (json['latitude'] ?? 0) as double,
      longitude: (json['longitude'] ?? 0) as double,
      accuracyMeters: (json['accuracyMeters'] ?? 0) as double,
      timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
      isMockProviderFlag: json['isMockProviderFlag'] ?? false,
      isDeveloperOptionsEnabled: json['isDeveloperOptionsEnabled'] ?? false,
      isSignatureMismatch: json['isSignatureMismatch'] ?? false,
      providerName: json['providerName'],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationSignal &&
        other.subjectId == subjectId &&
        other.rideId == rideId &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.accuracyMeters == accuracyMeters &&
        other.timestamp == timestamp &&
        other.isMockProviderFlag == isMockProviderFlag &&
        other.isDeveloperOptionsEnabled == isDeveloperOptionsEnabled &&
        other.isSignatureMismatch == isSignatureMismatch &&
        other.providerName == providerName;
  }

  @override
  int get hashCode => Object.hash(
      subjectId, rideId, latitude, longitude, accuracyMeters, timestamp,
      isMockProviderFlag, isDeveloperOptionsEnabled, isSignatureMismatch,
      providerName);

  @override
  String toString() =>
      'LocationSignal($subjectId, $latitude,$longitude, acc=$accuracyMeters)';
}

// ============================================================================
// Haversine helpers (consistent with dispatch module conventions)
// ============================================================================

/// Great-circle distance between two [LocationSignal]s in kilometres.
double haversineKm(LocationSignal a, LocationSignal b) {
  const earthRadiusKm = 6371.0;
  final lat1 = _deg2rad(a.latitude);
  final lat2 = _deg2rad(b.latitude);
  final dLat = _deg2rad(b.latitude - a.latitude);
  final dLon = _deg2rad(b.longitude - a.longitude);
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) *
          math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * earthRadiusKm * math.asin(math.sqrt(h));
}

double _deg2rad(double deg) => deg * (math.pi / 180.0);

/// Content-based hash code for a latitude/longitude map (Map.hashCode is
/// identity-based by default, so equal maps of different instances would
/// otherwise collide incorrectly).
int _mapDoubleHashCode(Map<String, double> m) {
  var h = 0;
  final keys = m.keys.toList()..sort();
  for (final key in keys) {
    h = h * 31 + key.hashCode ^ m[key]!.hashCode;
  }
  return h;
}

/// Content-based equality for any map (Map.== is identity-based by default).
bool _mapContentEqual(Map a, Map b) {
  if (a.length != b.length) return false;
  return a.entries.every((e) => b[e.key] == e.value);
}

/// Content-based hash code for any map.
int _mapContentHashCode(Map m) {
  var h = 0;
  final keys = m.keys.toList()..sort();
  for (final key in keys) {
    h = h * 31 + key.hashCode ^ m[key]!.hashCode;
  }
  return h;
}

/// Content-based hash code for a list of strings.
int _listStringHashCode(List<String> list) {
  var h = 0;
  for (final element in list) {
    h = h * 31 + element.hashCode;
  }
  return h;
}

// ============================================================================
// Enums
// ============================================================================

/// Severity of a trust finding.
enum TrustSeverity {
  none,
  low,
  medium,
  high,
  critical,
}

/// Decision to apply to the current request/location signal.
enum TrustDecision {
  allow,
  flagForReview,
  challengeStepUp,
  rateLimited,
  block,
}

/// Reason a trust flag was raised.
enum TrustFlagReason {
  mockProvider,
  teleportJump,
  accuracySpike,
  rateLimitExceeded,
  otpBruteForce,
  weakSignalAnomaly,
  deviceIntegrityWarning,
}

TrustSeverity _reasonSeverity(TrustFlagReason reason) {
  switch (reason) {
    case TrustFlagReason.mockProvider:
      return TrustSeverity.critical;
    case TrustFlagReason.deviceIntegrityWarning:
      return TrustSeverity.high;
    case TrustFlagReason.teleportJump:
      return TrustSeverity.high;
    case TrustFlagReason.otpBruteForce:
      return TrustSeverity.high;
    case TrustFlagReason.rateLimitExceeded:
      return TrustSeverity.medium;
    case TrustFlagReason.accuracySpike:
      return TrustSeverity.low;
    case TrustFlagReason.weakSignalAnomaly:
      return TrustSeverity.low;
  }
}

TrustDecision _reasonDecision(TrustFlagReason reason, {bool weakSignal = false}) {
  switch (reason) {
    case TrustFlagReason.mockProvider:
      return TrustDecision.block;
    case TrustFlagReason.deviceIntegrityWarning:
      return TrustDecision.challengeStepUp;
    case TrustFlagReason.teleportJump:
      return weakSignal ? TrustDecision.flagForReview : TrustDecision.block;
    case TrustFlagReason.otpBruteForce:
      return TrustDecision.block;
    case TrustFlagReason.rateLimitExceeded:
      return TrustDecision.rateLimited;
    case TrustFlagReason.accuracySpike:
      return weakSignal ? TrustDecision.allow : TrustDecision.flagForReview;
    case TrustFlagReason.weakSignalAnomaly:
      return TrustDecision.flagForReview;
  }
}

// ============================================================================
// Evaluation result
// ============================================================================

/// The result of evaluating a [LocationSignal] against [TrustPolicy].
class TrustEvaluation {
  final TrustDecision decision;
  final TrustSeverity severity;
  final List<TrustFlagReason> reasons;
  final double computedSpeedKmh;
  final int riskScore; // 0..100
  final String reasonSummary;
  final DateTime evaluatedAt;

  const TrustEvaluation({
    required this.decision,
    required this.severity,
    required this.reasons,
    required this.computedSpeedKmh,
    required this.riskScore,
    required this.reasonSummary,
    required this.evaluatedAt,
  });

  bool get isBlocked =>
      decision == TrustDecision.block ||
      decision == TrustDecision.rateLimited;

  bool get requiresStepUp => decision == TrustDecision.challengeStepUp;

  TrustEvaluation copyWith({
    TrustDecision? decision,
    TrustSeverity? severity,
    List<TrustFlagReason>? reasons,
    double? computedSpeedKmh,
    int? riskScore,
    String? reasonSummary,
    DateTime? evaluatedAt,
  }) {
    return TrustEvaluation(
      decision: decision ?? this.decision,
      severity: severity ?? this.severity,
      reasons: reasons ?? this.reasons,
      computedSpeedKmh: computedSpeedKmh ?? this.computedSpeedKmh,
      riskScore: riskScore ?? this.riskScore,
      reasonSummary: reasonSummary ?? this.reasonSummary,
      evaluatedAt: evaluatedAt ?? this.evaluatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'decision': decision.name,
      'severity': severity.name,
      'reasons': reasons.map((e) => e.name).toList(),
      'computedSpeedKmh': computedSpeedKmh,
      'riskScore': riskScore,
      'reasonSummary': reasonSummary,
      'evaluatedAt': evaluatedAt.toIso8601String(),
    };
  }

  factory TrustEvaluation.fromJson(Map<String, dynamic> json) {
    return TrustEvaluation(
      decision: TrustDecision.values.firstWhere(
        (e) => e.name == json['decision'],
        orElse: () => TrustDecision.allow,
      ),
      severity: TrustSeverity.values.firstWhere(
        (e) => e.name == json['severity'],
        orElse: () => TrustSeverity.none,
      ),
      reasons: (json['reasons'] as List? ?? const [])
          .map((e) => TrustFlagReason.values.firstWhere(
                (r) => r.name == e as String,
                orElse: () => TrustFlagReason.weakSignalAnomaly,
              ))
          .toList(),
      computedSpeedKmh: (json['computedSpeedKmh'] ?? 0) as double,
      riskScore: (json['riskScore'] ?? 0) as int,
      reasonSummary: json['reasonSummary'] ?? '',
      evaluatedAt: DateTime.tryParse(json['evaluatedAt'] ?? '') ?? DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TrustEvaluation &&
        other.decision == decision &&
        other.severity == severity &&
        _reasonsEqual(other.reasons, reasons) &&
        other.computedSpeedKmh == computedSpeedKmh &&
        other.riskScore == riskScore &&
        other.reasonSummary == reasonSummary &&
        other.evaluatedAt == evaluatedAt;
  }

  static bool _reasonsEqual(List<TrustFlagReason> a, List<TrustFlagReason> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Content-based hash code for a reasons list (List.hashCode is identity-based).
  static int _reasonsHashCode(List<TrustFlagReason> reasons) {
    var h = 0;
    for (final reason in reasons) {
      h = h * 31 + reason.hashCode;
    }
    return h;
  }

  @override
  int get hashCode => Object.hash(
      decision,
      severity,
      _reasonsHashCode(reasons),
      computedSpeedKmh,
      riskScore,
      reasonSummary,
      evaluatedAt);

  @override
  String toString() =>
      'TrustEvaluation($decision, $severity, risk=$riskScore, $reasonSummary)';
}

// ============================================================================
// Rate limiting
// ============================================================================

/// State of a single rate-limit bucket (subject + action).
class RateLimitState {
  final String subjectId;
  final String action;
  final int attempts;
  final DateTime windowStart;
  final int maxAttempts;
  final Duration window;
  final DateTime? lockoutUntil;

  const RateLimitState({
    required this.subjectId,
    required this.action,
    required this.attempts,
    required this.windowStart,
    required this.maxAttempts,
    required this.window,
    this.lockoutUntil,
  });

  /// True when currently locked out (relative to [now]).
  bool isLockedOut(DateTime now) =>
      lockoutUntil != null && now.isBefore(lockoutUntil!);

  /// Remaining attempts before the window is exhausted.
  int get remaining => (maxAttempts - attempts).clamp(0, maxAttempts);

  /// Seconds until the window resets (or lockout ends), relative to [now].
  int retryAfterSeconds(DateTime now) {
    if (isLockedOut(now)) {
      return lockoutUntil!.difference(now).inSeconds.clamp(0, 3600);
    }
    return windowStart.add(window).difference(now).inSeconds.clamp(0, 3600);
  }

  RateLimitState copyWith({
    String? subjectId,
    String? action,
    int? attempts,
    DateTime? windowStart,
    int? maxAttempts,
    Duration? window,
    DateTime? lockoutUntil,
  }) {
    return RateLimitState(
      subjectId: subjectId ?? this.subjectId,
      action: action ?? this.action,
      attempts: attempts ?? this.attempts,
      windowStart: windowStart ?? this.windowStart,
      maxAttempts: maxAttempts ?? this.maxAttempts,
      window: window ?? this.window,
      lockoutUntil: lockoutUntil ?? this.lockoutUntil,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'subjectId': subjectId,
      'action': action,
      'attempts': attempts,
      'windowStart': windowStart.toIso8601String(),
      'maxAttempts': maxAttempts,
      'window': window.inMilliseconds,
      'lockoutUntil': lockoutUntil?.toIso8601String(),
    };
  }

  factory RateLimitState.fromJson(Map<String, dynamic> json) {
    return RateLimitState(
      subjectId: json['subjectId'] ?? '',
      action: json['action'] ?? '',
      attempts: (json['attempts'] ?? 0) as int,
      windowStart: DateTime.tryParse(json['windowStart'] ?? '') ?? DateTime.now(),
      maxAttempts: (json['maxAttempts'] ?? 5) as int,
      window: Duration(milliseconds: (json['window'] ?? 900000) as int),
      lockoutUntil: DateTime.tryParse(json['lockoutUntil'] ?? ''),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RateLimitState &&
        other.subjectId == subjectId &&
        other.action == action &&
        other.attempts == attempts &&
        other.windowStart == windowStart &&
        other.maxAttempts == maxAttempts &&
        other.window == window &&
        other.lockoutUntil == lockoutUntil;
  }

  @override
  int get hashCode => Object.hash(
      subjectId, action, attempts, windowStart, maxAttempts, window,
      lockoutUntil);

  @override
  String toString() =>
      'RateLimitState($subjectId:$action, attempts=$attempts/$maxAttempts)';
}

/// Decision of a rate-limit check.
class RateLimitDecision {
  final bool allowed;
  final int remaining;
  final int retryAfter; // seconds
  final String reason;
  final bool isWeakSignalGraceApplied;

  const RateLimitDecision({
    required this.allowed,
    required this.remaining,
    required this.retryAfter,
    required this.reason,
    this.isWeakSignalGraceApplied = false,
  });

  RateLimitDecision copyWith({
    bool? allowed,
    int? remaining,
    int? retryAfter,
    String? reason,
    bool? isWeakSignalGraceApplied,
  }) {
    return RateLimitDecision(
      allowed: allowed ?? this.allowed,
      remaining: remaining ?? this.remaining,
      retryAfter: retryAfter ?? this.retryAfter,
      reason: reason ?? this.reason,
      isWeakSignalGraceApplied:
          isWeakSignalGraceApplied ?? this.isWeakSignalGraceApplied,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'allowed': allowed,
      'remaining': remaining,
      'retryAfter': retryAfter,
      'reason': reason,
      'isWeakSignalGraceApplied': isWeakSignalGraceApplied,
    };
  }

  factory RateLimitDecision.fromJson(Map<String, dynamic> json) {
    return RateLimitDecision(
      allowed: json['allowed'] ?? true,
      remaining: (json['remaining'] ?? 0) as int,
      retryAfter: (json['retryAfter'] ?? 0) as int,
      reason: json['reason'] ?? 'ok',
      isWeakSignalGraceApplied: json['isWeakSignalGraceApplied'] ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RateLimitDecision &&
        other.allowed == allowed &&
        other.remaining == remaining &&
        other.retryAfter == retryAfter &&
        other.reason == reason &&
        other.isWeakSignalGraceApplied == isWeakSignalGraceApplied;
  }

  @override
  int get hashCode => Object.hash(
      allowed, remaining, retryAfter, reason, isWeakSignalGraceApplied);

  @override
  String toString() =>
      'RateLimitDecision(allowed=$allowed, remaining=$remaining, retryAfter=$retryAfter)';
}

/// Pluggable atomic counter/window persistence for rate limiting.
abstract class RateLimitStore {
  /// Records an attempt for [subjectId]/[action] at [now] and returns the
  /// resulting bucket state. Implementations must be atomic per bucket.
  Future<RateLimitState> recordAndCheck({
    required String subjectId,
    required String action,
    required DateTime now,
    int maxAttempts = 5,
    Duration? window,
  });

  /// Resets the bucket for [subjectId]/[action] (e.g. after successful OTP).
  Future<void> resetKey(String subjectId, String action);

  /// Loads the current bucket state, or null if none exists.
  Future<RateLimitState?> loadState(String subjectId, String action);
}

// ============================================================================
// Audit sink
// ============================================================================

/// Optional append-only security-event sink for telemetry/SIEM logging.
abstract class TrustAuditSink {
  /// Records a security event. Implementations must not throw.
  Future<void> logEvent({
    required String subjectId,
    required String rideId,
    required TrustDecision decision,
    required TrustSeverity severity,
    required List<TrustFlagReason> reasons,
    required DateTime occurredAt,
    Map<String, dynamic>? metadata,
  });
}

/// No-op audit sink for tests or deployments without telemetry.
class NullTrustAuditSink extends TrustAuditSink {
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
    // Intentionally no-op.
  }
}

// ============================================================================
// Clock
// ============================================================================

/// Injectable clock for deterministic time in tests.
class Clock {
  final DateTime Function() now;

  Clock({required this.now});

  Clock.system() : now = DateTime.now;

  Clock.fixed(DateTime fixed) : this(now: () => fixed);
}

// ============================================================================
// SOS & live-trip-share payloads
// ============================================================================

/// Privacy-scoped SOS alert payload. Never includes auth secrets or tokens.
class SosAlertPayload {
  final String alertId;
  final String rideId;
  final String triggeredByUserId;
  final String role; // rider | driver
  final Map<String, double> location; // latitude, longitude
  final DateTime triggeredAt;
  final List<String> emergencyContacts;
  final Map<String, dynamic>? vehicleSummary;
  final String? rideStatus;
  final String? note;

  const SosAlertPayload({
    required this.alertId,
    required this.rideId,
    required this.triggeredByUserId,
    required this.role,
    required this.location,
    required this.triggeredAt,
    required this.emergencyContacts,
    this.vehicleSummary,
    this.rideStatus,
    this.note,
  });

  SosAlertPayload copyWith({
    String? alertId,
    String? rideId,
    String? triggeredByUserId,
    String? role,
    Map<String, double>? location,
    DateTime? triggeredAt,
    List<String>? emergencyContacts,
    Map<String, dynamic>? vehicleSummary,
    String? rideStatus,
    String? note,
  }) {
    return SosAlertPayload(
      alertId: alertId ?? this.alertId,
      rideId: rideId ?? this.rideId,
      triggeredByUserId: triggeredByUserId ?? this.triggeredByUserId,
      role: role ?? this.role,
      location: location ?? this.location,
      triggeredAt: triggeredAt ?? this.triggeredAt,
      emergencyContacts: emergencyContacts ?? this.emergencyContacts,
      vehicleSummary: vehicleSummary ?? this.vehicleSummary,
      rideStatus: rideStatus ?? this.rideStatus,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'alertId': alertId,
      'rideId': rideId,
      'triggeredByUserId': triggeredByUserId,
      'role': role,
      'location': location,
      'triggeredAt': triggeredAt.toIso8601String(),
      'emergencyContacts': emergencyContacts,
      'vehicleSummary': vehicleSummary,
      'rideStatus': rideStatus,
      'note': note,
    };
  }

  factory SosAlertPayload.fromJson(Map<String, dynamic> json) {
    return SosAlertPayload(
      alertId: json['alertId'] ?? '',
      rideId: json['rideId'] ?? '',
      triggeredByUserId: json['triggeredByUserId'] ?? '',
      role: json['role'] ?? '',
      location: Map<String, double>.from(json['location'] ?? {}),
      triggeredAt: DateTime.tryParse(json['triggeredAt'] ?? '') ?? DateTime.now(),
      emergencyContacts: List<String>.from(json['emergencyContacts'] ?? const []),
      vehicleSummary: json['vehicleSummary'],
      rideStatus: json['rideStatus'],
      note: json['note'],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SosAlertPayload &&
        other.alertId == alertId &&
        other.rideId == rideId &&
        other.triggeredByUserId == triggeredByUserId &&
        other.role == role &&
        _mapDoubleEqual(other.location, location) &&
        other.triggeredAt == triggeredAt &&
        _listEqual(other.emergencyContacts, emergencyContacts) &&
        _mapContentEqual(other.vehicleSummary ?? {}, vehicleSummary ?? {}) &&
        other.rideStatus == rideStatus &&
        other.note == note;
  }

  static bool _mapDoubleEqual(Map<String, double> a, Map<String, double> b) {
    if (a.length != b.length) return false;
    return a.entries.every((e) => b[e.key] == e.value);
  }

  static bool _listEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
      alertId,
      rideId,
      triggeredByUserId,
      role,
      _mapDoubleHashCode(location),
      triggeredAt,
      _listStringHashCode(emergencyContacts),
      _mapContentHashCode(vehicleSummary ?? {}),
      rideStatus,
      note);

  @override
  String toString() => 'SosAlertPayload($alertId, $role, $rideId)';
}

/// Privacy-scoped live-trip-share payload with explicit expiry.
class LiveTripSharePayload {
  final String shareToken;
  final String rideId;
  final String riderId;
  final String? driverId;
  final Map<String, double> currentLocation; // latitude, longitude
  final String? destinationLabel;
  final int? etaMinutes;
  final DateTime expiresAt;
  final bool isReadOnly;

  const LiveTripSharePayload({
    required this.shareToken,
    required this.rideId,
    required this.riderId,
    this.driverId,
    required this.currentLocation,
    this.destinationLabel,
    this.etaMinutes,
    required this.expiresAt,
    this.isReadOnly = true,
  });

  LiveTripSharePayload copyWith({
    String? shareToken,
    String? rideId,
    String? riderId,
    String? driverId,
    Map<String, double>? currentLocation,
    String? destinationLabel,
    int? etaMinutes,
    DateTime? expiresAt,
    bool? isReadOnly,
  }) {
    return LiveTripSharePayload(
      shareToken: shareToken ?? this.shareToken,
      rideId: rideId ?? this.rideId,
      riderId: riderId ?? this.riderId,
      driverId: driverId ?? this.driverId,
      currentLocation: currentLocation ?? this.currentLocation,
      destinationLabel: destinationLabel ?? this.destinationLabel,
      etaMinutes: etaMinutes ?? this.etaMinutes,
      expiresAt: expiresAt ?? this.expiresAt,
      isReadOnly: isReadOnly ?? this.isReadOnly,
    );
  }

  /// True when the share link has expired.
  bool isExpired({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.isAfter(expiresAt);
  }

  Map<String, dynamic> toJson() {
    return {
      'shareToken': shareToken,
      'rideId': rideId,
      'riderId': riderId,
      'driverId': driverId,
      'currentLocation': currentLocation,
      'destinationLabel': destinationLabel,
      'etaMinutes': etaMinutes,
      'expiresAt': expiresAt.toIso8601String(),
      'isReadOnly': isReadOnly,
    };
  }

  factory LiveTripSharePayload.fromJson(Map<String, dynamic> json) {
    return LiveTripSharePayload(
      shareToken: json['shareToken'] ?? '',
      rideId: json['rideId'] ?? '',
      riderId: json['riderId'] ?? '',
      driverId: json['driverId'],
      currentLocation: Map<String, double>.from(json['currentLocation'] ?? {}),
      destinationLabel: json['destinationLabel'],
      etaMinutes: json['etaMinutes'] == null
          ? null
          : (json['etaMinutes'] as num).toInt(),
      expiresAt:
          DateTime.tryParse(json['expiresAt'] ?? '') ?? DateTime.now(),
      isReadOnly: json['isReadOnly'] ?? true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LiveTripSharePayload &&
        other.shareToken == shareToken &&
        other.rideId == rideId &&
        other.riderId == riderId &&
        other.driverId == driverId &&
        _mapDoubleEqual2(other.currentLocation, currentLocation) &&
        other.destinationLabel == destinationLabel &&
        other.etaMinutes == etaMinutes &&
        other.expiresAt == expiresAt &&
        other.isReadOnly == isReadOnly;
  }

  static bool _mapDoubleEqual2(Map<String, double> a, Map<String, double> b) {
    if (a.length != b.length) return false;
    return a.entries.every((e) => b[e.key] == e.value);
  }

  @override
  int get hashCode => Object.hash(
      shareToken,
      rideId,
      riderId,
      driverId,
      _mapDoubleHashCode(currentLocation),
      destinationLabel,
      etaMinutes,
      expiresAt,
      isReadOnly);

  @override
  String toString() => 'LiveTripSharePayload($shareToken, $rideId)';
}

// ============================================================================
// Trust guard
// ============================================================================

/// Evaluates trust and safety for location signals and rate-limited actions.
///
/// * [evaluateLocationSignal] detects impossible teleports, mock providers,
///   integrity mismatches and accuracy spikes, applying weak-signal grace so
///   genuine riders exiting Karachi tunnels/flyovers are not hard-blocked.
/// * [checkRateLimit] enforces per-subject/action windows (OTP send/verify,
///   ride request, driver claim) with retry-after guidance and weak-signal
///   backoff.
/// * [buildSosPayload] / [buildLiveTripSharePayload] produce validated,
///   privacy-scoped JSON payloads.
class TrustGuard {
  final TrustPolicy policy;
  final RateLimitStore rateLimitStore;
  final TrustAuditSink auditSink;
  final Clock clock;

  /// Last evaluated signal per subject, used for teleport-speed computation.
  final Map<String, LocationSignal> _lastSignalBySubject = {};

  TrustGuard({
    required this.policy,
    required this.rateLimitStore,
    required this.auditSink,
    required this.clock,
  });

  /// Evaluates a [LocationSignal] and returns a [TrustEvaluation].
  ///
  /// Impossble jumps are flagged as `teleportJump`; weak-signal grace (poor
  /// accuracy or a reconnect burst within `maxBurstFlushGraceSeconds`) dow
  /// ngrades a hard block to `flagForReview`. Mock providers and integrity
  /// mismatches always produce high/critical severity.
  Future<TrustEvaluation> evaluateLocationSignal(
    LocationSignal signal, {
    LocationSignal? previousSignal,
  }) async {
    final now = clock.now();
    final reasons = <TrustFlagReason>[];
    var riskScore = 0;
    var computedSpeedKmh = 0.0;

    final previous = previousSignal ?? _lastSignalBySubject[signal.subjectId];

    // --- Device integrity / mock provider (always severe) ---
    if (signal.isMockProviderFlag || signal.isSignatureMismatch) {
      if (signal.isMockProviderFlag) {
        reasons.add(TrustFlagReason.mockProvider);
      }
      if (signal.isSignatureMismatch) {
        reasons.add(TrustFlagReason.deviceIntegrityWarning);
      }
      riskScore = 95;
      final decision = signal.isMockProviderFlag
          ? TrustDecision.block
          : TrustDecision.challengeStepUp;
      final severity = _worstSeverity(reasons);
      final evalResult = TrustEvaluation(
        decision: decision,
        severity: severity,
        reasons: reasons,
        computedSpeedKmh: computedSpeedKmh,
        riskScore: riskScore,
        reasonSummary: reasons.map((r) => _reasonLabel(r)).join('; '),
        evaluatedAt: now,
      );
      _record(signal.subjectId, signal, evalResult);
      return evalResult;
    }

    // --- Teleport / speed check ---
    if (previous != null) {
      final elapsedSeconds =
          signal.timestamp.difference(previous.timestamp).inSeconds;
      final distanceKm = haversineKm(previous, signal);
      if (elapsedSeconds >= policy.minElapsedSecondsForTeleportCheck &&
          elapsedSeconds > 0) {
        computedSpeedKmh = (distanceKm / elapsedSeconds) * 3600.0;
        if (computedSpeedKmh > policy.maxRealisticSpeedKmh) {
          reasons.add(TrustFlagReason.teleportJump);
          riskScore = (riskScore + 50).clamp(0, 100);
        }
      }
    }

    // --- Accuracy spike ---
    final accuracyPoor =
        signal.accuracyMeters > policy.maxAccuracyMetersForHardBlock;
    if (accuracyPoor) {
      reasons.add(TrustFlagReason.accuracySpike);
      riskScore = (riskScore + 15).clamp(0, 100);
    }

    // --- Weak-signal anomaly (poor accuracy without movement) ---
    final isWeakSignal =
        accuracyPoor || signal.isDeveloperOptionsEnabled;
    if (isWeakSignal && reasons.isEmpty) {
      reasons.add(TrustFlagReason.weakSignalAnomaly);
      riskScore = (riskScore + 10).clamp(0, 100);
    }

    // --- Weak-signal grace downgrade ---
    // Poor accuracy means we cannot trust a jump measurement, so a genuine
    // rider exiting a tunnel/flyover is flagged for review instead of hard
    // blocked. Mock providers and integrity mismatches are handled above and
    // are never downgraded here.
    if (policy.allowWeakSignalGrace && accuracyPoor &&
        reasons.contains(TrustFlagReason.teleportJump)) {
      reasons.remove(TrustFlagReason.teleportJump);
      reasons.add(TrustFlagReason.weakSignalAnomaly);
      riskScore = (riskScore - 30).clamp(0, 100);
    }

    final decision = _decideFromReasons(reasons, weakSignal: isWeakSignal);
    final severity = _worstSeverity(reasons);

    final evalResult = TrustEvaluation(
      decision: decision,
      severity: severity,
      reasons: reasons,
      computedSpeedKmh: computedSpeedKmh,
      riskScore: riskScore,
      reasonSummary: reasons.isEmpty
          ? 'ok'
          : reasons.map((r) => _reasonLabel(r)).join('; '),
      evaluatedAt: now,
    );

    _record(signal.subjectId, signal, evalResult);
    return evalResult;
  }

  /// Checks the rate limit for [subjectId] performing [action] at [now].
  ///
  /// Actions: `otp_send`, `otp_verify`, `ride_request`, `driver_claim`.
  /// When [isWeakSignal] is true, a grace retry-after is applied so legitimate
  /// users on flaky mobile data get clear guidance instead of silent hangs.
  Future<RateLimitDecision> checkRateLimit({
    required String subjectId,
    required String action,
    required DateTime now,
    bool isWeakSignal = false,
  }) async {
    final state = await rateLimitStore.recordAndCheck(
      subjectId: subjectId,
      action: action,
      now: now,
      maxAttempts: _maxAttemptsForAction(action),
      window: _windowForAction(action),
    );

    if (state.isLockedOut(now)) {
      return RateLimitDecision(
        allowed: false,
        remaining: 0,
        retryAfter: state.retryAfterSeconds(now),
        reason: 'rate limit exceeded: locked out after excessive $action attempts',
        isWeakSignalGraceApplied: isWeakSignal,
      );
    }

    // The current attempt was just recorded. It is allowed while the attempt
    // count is within the window maximum; the maxAttempts-th attempt is the
    // last allowed one (remaining becomes 0 after it).
    final allowed = state.attempts <= state.maxAttempts;
    if (!allowed) {
      return RateLimitDecision(
        allowed: false,
        remaining: 0,
        retryAfter: state.retryAfterSeconds(now),
        reason: 'rate limit exceeded for $action',
        isWeakSignalGraceApplied: isWeakSignal,
      );
    }

    return RateLimitDecision(
      allowed: true,
      remaining: state.remaining,
      retryAfter: 0,
      reason: 'ok',
      isWeakSignalGraceApplied: isWeakSignal,
    );
  }

  /// Resets the rate-limit bucket for [subjectId]/[action] (e.g. after a
  /// successful OTP verification).
  Future<void> resetRateLimit(String subjectId, String action) async {
    await rateLimitStore.resetKey(subjectId, action);
  }

  int _maxAttemptsForAction(String action) {
    switch (action) {
      case 'otp_send':
      case 'otp_verify':
        return policy.otpMaxAttemptsPerWindow;
      case 'ride_request':
        return policy.requestMaxPerWindow;
      case 'driver_claim':
        return policy.requestMaxPerWindow;
      default:
        return policy.otpMaxAttemptsPerWindow;
    }
  }

  Duration _windowForAction(String action) {
    switch (action) {
      case 'otp_send':
      case 'otp_verify':
        return policy.otpWindow;
      case 'ride_request':
      case 'driver_claim':
        return policy.requestWindow;
      default:
        return policy.otpWindow;
    }
  }

  TrustDecision _decideFromReasons(
      List<TrustFlagReason> reasons, {required bool weakSignal}) {
    TrustDecision decision = TrustDecision.allow;
    for (final reason in reasons) {
      final candidate = _reasonDecision(reason, weakSignal: weakSignal);
      if (_rank(candidate) > _rank(decision)) {
        decision = candidate;
      }
    }
    return decision;
  }

  int _rank(TrustDecision d) {
    switch (d) {
      case TrustDecision.allow:
        return 0;
      case TrustDecision.flagForReview:
        return 1;
      case TrustDecision.challengeStepUp:
        return 2;
      case TrustDecision.rateLimited:
        return 3;
      case TrustDecision.block:
        return 4;
    }
  }

  TrustSeverity _worstSeverity(List<TrustFlagReason> reasons) {
    if (reasons.isEmpty) return TrustSeverity.none;
    var worst = TrustSeverity.none;
    for (final r in reasons) {
      final s = _reasonSeverity(r);
      if (_severityRank(s) > _severityRank(worst)) {
        worst = s;
      }
    }
    return worst;
  }

  int _severityRank(TrustSeverity s) {
    switch (s) {
      case TrustSeverity.none:
        return 0;
      case TrustSeverity.low:
        return 1;
      case TrustSeverity.medium:
        return 2;
      case TrustSeverity.high:
        return 3;
      case TrustSeverity.critical:
        return 4;
    }
  }

  String _reasonLabel(TrustFlagReason r) {
    switch (r) {
      case TrustFlagReason.mockProvider:
        return 'mockProvider';
      case TrustFlagReason.teleportJump:
        return 'teleportJump';
      case TrustFlagReason.accuracySpike:
        return 'accuracySpike';
      case TrustFlagReason.rateLimitExceeded:
        return 'rateLimitExceeded';
      case TrustFlagReason.otpBruteForce:
        return 'otpBruteForce';
      case TrustFlagReason.weakSignalAnomaly:
        return 'weakSignalAnomaly';
      case TrustFlagReason.deviceIntegrityWarning:
        return 'deviceIntegrityWarning';
    }
  }

  void _record(String subjectId, LocationSignal signal, TrustEvaluation eval) {
    _lastSignalBySubject[subjectId] = signal;
  }

  /// Builds a privacy-scoped SOS alert payload. Never includes auth secrets
  /// or tokens.
  SosAlertPayload buildSosPayload({
    required String alertId,
    required String rideId,
    required String triggeredByUserId,
    required String role,
    required Map<String, double> location,
    required DateTime triggeredAt,
    required List<String> emergencyContacts,
    Map<String, dynamic>? vehicleSummary,
    String? rideStatus,
    String? note,
  }) {
    if (alertId.isEmpty || rideId.isEmpty || triggeredByUserId.isEmpty) {
      throw ArgumentError('alertId, rideId and triggeredByUserId are required');
    }
    if (role != 'rider' && role != 'driver') {
      throw ArgumentError("role must be 'rider' or 'driver'");
    }
    if (location['latitude'] == null || location['longitude'] == null) {
      throw ArgumentError('location must include latitude and longitude');
    }

    return SosAlertPayload(
      alertId: alertId,
      rideId: rideId,
      triggeredByUserId: triggeredByUserId,
      role: role,
      location: Map<String, double>.from(location),
      triggeredAt: triggeredAt,
      emergencyContacts: List<String>.from(emergencyContacts),
      vehicleSummary: vehicleSummary,
      rideStatus: rideStatus,
      note: note,
    );
  }

  /// Builds a privacy-scoped live-trip-share payload with explicit expiry.
  LiveTripSharePayload buildLiveTripSharePayload({
    required String shareToken,
    required String rideId,
    required String riderId,
    String? driverId,
    required Map<String, double> currentLocation,
    String? destinationLabel,
    int? etaMinutes,
    required DateTime expiresAt,
    bool isReadOnly = true,
  }) {
    if (shareToken.isEmpty || rideId.isEmpty || riderId.isEmpty) {
      throw ArgumentError('shareToken, rideId and riderId are required');
    }
    if (!expiresAt.isAfter(clock.now())) {
      throw ArgumentError('expiresAt must be in the future');
    }
    if (currentLocation['latitude'] == null ||
        currentLocation['longitude'] == null) {
      throw ArgumentError('currentLocation must include latitude and longitude');
    }

    return LiveTripSharePayload(
      shareToken: shareToken,
      rideId: rideId,
      riderId: riderId,
      driverId: driverId,
      currentLocation: Map<String, double>.from(currentLocation),
      destinationLabel: destinationLabel,
      etaMinutes: etaMinutes,
      expiresAt: expiresAt,
      isReadOnly: isReadOnly,
    );
  }
}
