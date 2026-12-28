/// SOS alert and live-trip share client for SafarRide (Karachi launch).
///
/// Contract-first: SOS alerts and live-trip shares are delivered through a
/// masked phone relay. Share tokens are signed and expiring; the signing key
/// is owned by an injected [ShareTokenSigner] and is never hardcoded here.
/// Relay transport, token storage, and audit logging are injected through
/// [PhoneRelayClient], [ShareTokenStore], and [AuditLogger].
///
/// Every action emits [AuditMetadata]. Errors distinguish retryable
/// (transport, transient server) from non-retryable (expired/invalid token,
/// malformed request) via [isRetryableSosError], so callers apply the right
/// retry policy.
library;

import 'dart:async';

// ============================================================================
// Signed, expiring live-trip share token
// ============================================================================

/// A signed, time-bounded live-trip share token.
///
/// The [token] value is transmitted to sharees; the [signature] is produced
/// by [ShareTokenSigner] and verified before any share is delivered.
class ShareToken {
  const ShareToken({
    required this.token,
    required this.rideId,
    required this.riderId,
    required this.issuedAt,
    required this.expiresAt,
    required this.signature,
    this.driverId,
    this.scope = 'live_trip_share',
  });

  /// Opaque token value transmitted to sharees (not a secret by itself).
  final String token;

  /// Id of the ride being shared.
  final String rideId;

  /// Id of the rider sharing the trip.
  final String riderId;

  /// Id of the driver on the trip, if known.
  final String? driverId;

  /// When the token was issued.
  final DateTime issuedAt;

  /// When the token expires. After this instant the token must be rejected.
  final DateTime expiresAt;

  /// Opaque signature produced by [ShareTokenSigner.sign].
  final String signature;

  /// Authorization scope, e.g. `live_trip_share`.
  final String scope;

  /// True when [expiresAt] has passed relative to [now].
  bool isExpired({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.isAfter(expiresAt);
  }

  /// True when the token is well formed and not expired.
  bool isValid({DateTime? now}) =>
      token.isNotEmpty && signature.isNotEmpty && !isExpired(now: now);

  ShareToken copyWith({
    String? token,
    String? rideId,
    String? riderId,
    String? driverId,
    DateTime? issuedAt,
    DateTime? expiresAt,
    String? signature,
    String? scope,
  }) {
    return ShareToken(
      token: token ?? this.token,
      rideId: rideId ?? this.rideId,
      riderId: riderId ?? this.riderId,
      driverId: driverId ?? this.driverId,
      issuedAt: issuedAt ?? this.issuedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      signature: signature ?? this.signature,
      scope: scope ?? this.scope,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'token': token,
      'rideId': rideId,
      'riderId': riderId,
      'driverId': driverId,
      'issuedAt': issuedAt.toIso8601String(),
      'expiresAt': expiresAt.toIso8601String(),
      'signature': signature,
      'scope': scope,
    };
  }

  factory ShareToken.fromJson(Map<String, dynamic> json) {
    return ShareToken(
      token: json['token'] ?? '',
      rideId: json['rideId'] ?? '',
      riderId: json['riderId'] ?? '',
      driverId: json['driverId'],
      issuedAt: DateTime.tryParse(json['issuedAt'] ?? '') ?? DateTime.now(),
      expiresAt: DateTime.tryParse(json['expiresAt'] ?? '') ?? DateTime.now(),
      signature: json['signature'] ?? '',
      scope: json['scope'] ?? 'live_trip_share',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ShareToken &&
        other.token == token &&
        other.rideId == rideId &&
        other.riderId == riderId &&
        other.driverId == driverId &&
        other.issuedAt == issuedAt &&
        other.expiresAt == expiresAt &&
        other.signature == signature &&
        other.scope == scope;
  }

  @override
  int get hashCode => Object.hash(
      token, rideId, riderId, driverId, issuedAt, expiresAt, signature, scope);

  @override
  String toString() =>
      'ShareToken(token=$token, rideId=$rideId, expires=$expiresAt)';
}

/// Signs and verifies [ShareToken]s.
///
/// The signing key is owned by the implementation and is never visible in
/// this library; no keys or secrets are hardcoded here.
abstract class ShareTokenSigner {
  /// Produces the opaque [ShareToken.signature] for [token].
  String sign(ShareToken token);

  /// True when [token]'s signature is valid.
  bool verify(ShareToken token, {DateTime? now});
}

/// Thrown by [ShareTokenSigner] when signing or verification fails.
class ShareTokenSignerException implements Exception {
  const ShareTokenSignerException({required this.message});

  final String message;

  @override
  String toString() => 'ShareTokenSignerException: $message';
}

/// Deterministic fake [ShareTokenSigner] for tests (no real keys).
///
/// Signatures have the form `sig:<token>:<expiresAtMillis>:fake`; verification
/// recomputes them. Expiry is checked separately by [SosShareClient].
class FakeShareTokenSigner implements ShareTokenSigner {
  FakeShareTokenSigner({this.rejectToken});

  /// When set, [sign] throws [ShareTokenSignerException] for this token value.
  final String? rejectToken;

  @override
  String sign(ShareToken token) {
    if (token.token == rejectToken) {
      throw const ShareTokenSignerException(message: 'signing rejected for test token');
    }
    return 'sig:${token.token}:${token.expiresAt.millisecondsSinceEpoch}:fake';
  }

  @override
  bool verify(ShareToken token, {DateTime? now}) {
    final expected = 'sig:${token.token}:${token.expiresAt.millisecondsSinceEpoch}:fake';
    return token.signature == expected;
  }
}

// ============================================================================
// Token storage contract
// ============================================================================

/// Persists issued share tokens so they can be resolved and verified later.
abstract class ShareTokenStore {
  /// The token stored for [token], or null when none is stored or it was revoked.
  Future<ShareToken?> readShareToken(String token);

  /// Persists [token] (e.g. after [SosShareClient.issueShareToken]).
  Future<void> writeShareToken(ShareToken token);

  /// Revokes [token] so it can no longer be resolved.
  Future<void> revokeShareToken(String token);
}

/// In-memory [ShareTokenStore] for tests and offline development.
class InMemoryShareTokenStore implements ShareTokenStore {
  final Map<String, ShareToken> _tokens = {};

  @override
  Future<ShareToken?> readShareToken(String token) async => _tokens[token];

  @override
  Future<void> writeShareToken(ShareToken token) async {
    _tokens[token.token] = token;
  }

  @override
  Future<void> revokeShareToken(String token) async {
    _tokens.remove(token);
  }

  /// Unmodifiable view of every stored token (test assertions).
  Iterable<ShareToken> get tokens => List.unmodifiable(_tokens.values);

  /// Number of stored tokens.
  int get count => _tokens.length;

  /// Forgets every stored token (tests).
  void clear() => _tokens.clear();
}

// ============================================================================
// Masked phone relay models
// ============================================================================

/// A phone number presented with its middle digits masked.
///
/// Only the masked value ever leaves the app; the real phone number is never
/// transmitted by this client.
class MaskedPhone {
  const MaskedPhone({
    required this.countryCode,
    required this.maskedNumber,
    required this.lastFour,
  });

  /// E.164 country prefix, e.g. `+92` for Pakistan.
  final String countryCode;

  /// Number with middle digits replaced by `X`, e.g. `30XXXX4567`.
  final String maskedNumber;

  /// Last four digits, never masked.
  final String lastFour;

  /// Masks [rawPhone] (e.g. `+923001234567`) under [countryCode].
  ///
  /// The first two and last four digits of the national number remain
  /// visible; everything between is replaced by `X`.
  /// Throws [ArgumentError] when the phone has fewer than 6 national digits.
  factory MaskedPhone.mask(String rawPhone, {required String countryCode}) {
    final countryDigits = countryCode.replaceAll(RegExp(r'\D'), '');
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    final national = digits.startsWith(countryDigits)
        ? digits.substring(countryDigits.length)
        : digits;
    if (national.length < 6) {
      throw ArgumentError('Phone number too short to mask: $rawPhone');
    }
    final prefix = national.substring(0, 2);
    final middleX = 'X' * (national.length - 6);
    final lastFour = national.substring(national.length - 4);
    return MaskedPhone(
      countryCode: countryCode,
      maskedNumber: '$prefix$middleX$lastFour',
      lastFour: lastFour,
    );
  }

  /// The full masked display string, e.g. `+92 30XXXX4567`.
  String get display => '$countryCode $maskedNumber';

  Map<String, dynamic> toJson() {
    return {
      'countryCode': countryCode,
      'maskedNumber': maskedNumber,
      'lastFour': lastFour,
    };
  }

  factory MaskedPhone.fromJson(Map<String, dynamic> json) {
    return MaskedPhone(
      countryCode: json['countryCode'] ?? '',
      maskedNumber: json['maskedNumber'] ?? '',
      lastFour: json['lastFour'] ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MaskedPhone &&
        other.countryCode == countryCode &&
        other.maskedNumber == maskedNumber &&
        other.lastFour == lastFour;
  }

  @override
  int get hashCode => Object.hash(countryCode, maskedNumber, lastFour);

  @override
  String toString() => 'MaskedPhone($display)';
}

/// Channel used by the masked phone relay.
enum RelayChannel { sms, voice, push }

/// Delivery status reported by the relay.
enum RelayStatus { delivered, queued, failed, blocked }

/// Request sent to the masked phone relay.
///
/// Only [to] (masked) travels on the wire; the real phone number is never
/// transmitted by this client.
class MaskedPhoneRelayRequest {
  MaskedPhoneRelayRequest({
    required this.to,
    required this.rideId,
    required this.channel,
    required this.message,
    this.actorId,
    this.shareToken,
    this.metadata = const {},
  }) {
    if (rideId.isEmpty) throw ArgumentError('rideId is required');
    if (message.isEmpty) throw ArgumentError('message is required');
  }

  final MaskedPhone to;
  final String rideId;
  final RelayChannel channel;
  final String message;
  final String? actorId;
  /// Share token being shared, when the relay carries a live-trip link.
  final String? shareToken;
  final Map<String, dynamic> metadata;

  MaskedPhoneRelayRequest copyWith({
    MaskedPhone? to,
    String? rideId,
    RelayChannel? channel,
    String? message,
    String? actorId,
    String? shareToken,
    Map<String, dynamic>? metadata,
  }) {
    return MaskedPhoneRelayRequest(
      to: to ?? this.to,
      rideId: rideId ?? this.rideId,
      channel: channel ?? this.channel,
      message: message ?? this.message,
      actorId: actorId ?? this.actorId,
      shareToken: shareToken ?? this.shareToken,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'to': to.toJson(),
      'rideId': rideId,
      'channel': channel.name,
      'message': message,
      'actorId': actorId,
      'shareToken': shareToken,
      'metadata': metadata,
    };
  }

  factory MaskedPhoneRelayRequest.fromJson(Map<String, dynamic> json) {
    return MaskedPhoneRelayRequest(
      to: MaskedPhone.fromJson(_asMap(json['to']) ?? const {}),
      rideId: json['rideId'] ?? '',
      channel: _relayChannel(json['channel']),
      message: json['message'] ?? '',
      actorId: json['actorId'],
      shareToken: json['shareToken'],
      metadata: _asMap(json['metadata']) ?? const {},
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MaskedPhoneRelayRequest &&
        other.to == to &&
        other.rideId == rideId &&
        other.channel == channel &&
        other.message == message &&
        other.actorId == actorId &&
        other.shareToken == shareToken &&
        _mapContentEqual(other.metadata, metadata);
  }

  @override
  int get hashCode => Object.hash(
      to, rideId, channel, message, actorId, shareToken, _mapContentHashCode(metadata));

  @override
  String toString() =>
      'MaskedPhoneRelayRequest($rideId, ${to.display}, $channel)';
}

/// Response from the masked phone relay.
class MaskedPhoneRelayResponse {
  const MaskedPhoneRelayResponse({
    required this.relayId,
    required this.status,
    required this.maskedTo,
    required this.deliveredAt,
    this.costMinor,
    this.errorMessage,
  });

  final String relayId;
  final RelayStatus status;
  final MaskedPhone maskedTo;
  final DateTime deliveredAt;
  final int? costMinor;
  final String? errorMessage;

  /// True when the relay accepted the message (delivered or queued).
  bool get isSuccess =>
      status == RelayStatus.delivered || status == RelayStatus.queued;

  Map<String, dynamic> toJson() {
    return {
      'relayId': relayId,
      'status': status.name,
      'maskedTo': maskedTo.toJson(),
      'deliveredAt': deliveredAt.toIso8601String(),
      'costMinor': costMinor,
      'errorMessage': errorMessage,
    };
  }

  factory MaskedPhoneRelayResponse.fromJson(Map<String, dynamic> json) {
    return MaskedPhoneRelayResponse(
      relayId: json['relayId'] ?? '',
      status: _relayStatus(json['status']),
      maskedTo: MaskedPhone.fromJson(_asMap(json['maskedTo']) ?? const {}),
      deliveredAt: DateTime.tryParse(json['deliveredAt'] ?? '') ?? DateTime.now(),
      costMinor: json['costMinor'] as int?,
      errorMessage: json['errorMessage'],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MaskedPhoneRelayResponse &&
        other.relayId == relayId &&
        other.status == status &&
        other.maskedTo == maskedTo &&
        other.deliveredAt == deliveredAt &&
        other.costMinor == costMinor &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
      relayId, status, maskedTo, deliveredAt, costMinor, errorMessage);

  @override
  String toString() =>
      'MaskedPhoneRelayResponse($relayId, $status, ${maskedTo.display})';
}

/// Sends a masked-phone relay request. Implementations own the SMS/voice/push
/// gateway; this library never touches a real phone number or gateway secret.
abstract class PhoneRelayClient {
  Future<MaskedPhoneRelayResponse> relay(MaskedPhoneRelayRequest request);
}

/// Fake [PhoneRelayClient] for tests: returns a configured response or throws.
class FakePhoneRelayClient implements PhoneRelayClient {
  FakePhoneRelayClient({this.response, this.error, this.delay});

  final MaskedPhoneRelayResponse? response;
  final Object? error;
  final Duration? delay;

  /// Every request received by [relay], in order (test assertions).
  final List<MaskedPhoneRelayRequest> requests = [];

  int get callCount => requests.length;

  @override
  Future<MaskedPhoneRelayResponse> relay(MaskedPhoneRelayRequest request) async {
    requests.add(request);
    if (delay != null) await Future.delayed(delay!);
    if (error != null) throw error!;
    return response ??
        MaskedPhoneRelayResponse(
          relayId: 'relay_${requests.length}',
          status: RelayStatus.delivered,
          maskedTo: request.to,
          deliveredAt: DateTime.now(),
        );
  }

  void reset() => requests.clear();
}

// ============================================================================
// Audit metadata
// ============================================================================

/// Metadata recorded for every SOS/share action for post-incident review.
class AuditMetadata {
  const AuditMetadata({
    required this.eventId,
    required this.actorId,
    this.rideId,
    required this.action,
    required this.occurredAt,
    required this.outcome,
    required this.channel,
    this.retryCount = 0,
    this.metadata = const {},
  });

  /// Unique id of this audit event.
  final String eventId;
  final String actorId;
  final String? rideId;
  /// `sos_alert`, `live_trip_share`, `token_issue`, `token_resolve`, `token_revoke`.
  final String action;
  final DateTime occurredAt;
  /// `success`, `failure`, `expired_token`, `invalid_token`, `blocked`.
  final String outcome;
  final RelayChannel channel;
  final int retryCount;
  final Map<String, dynamic> metadata;

  AuditMetadata copyWith({
    String? eventId,
    String? actorId,
    String? rideId,
    String? action,
    DateTime? occurredAt,
    String? outcome,
    RelayChannel? channel,
    int? retryCount,
    Map<String, dynamic>? metadata,
  }) {
    return AuditMetadata(
      eventId: eventId ?? this.eventId,
      actorId: actorId ?? this.actorId,
      rideId: rideId ?? this.rideId,
      action: action ?? this.action,
      occurredAt: occurredAt ?? this.occurredAt,
      outcome: outcome ?? this.outcome,
      channel: channel ?? this.channel,
      retryCount: retryCount ?? this.retryCount,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'eventId': eventId,
      'actorId': actorId,
      'rideId': rideId,
      'action': action,
      'occurredAt': occurredAt.toIso8601String(),
      'outcome': outcome,
      'channel': channel.name,
      'retryCount': retryCount,
      'metadata': metadata,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuditMetadata &&
        other.eventId == eventId &&
        other.actorId == actorId &&
        other.rideId == rideId &&
        other.action == action &&
        other.occurredAt == occurredAt &&
        other.outcome == outcome &&
        other.channel == channel &&
        other.retryCount == retryCount &&
        _mapContentEqual(other.metadata, metadata);
  }

  @override
  int get hashCode => Object.hash(
      eventId, actorId, rideId, action, occurredAt, outcome, channel,
      retryCount, _mapContentHashCode(metadata));

  @override
  String toString() => 'AuditMetadata($eventId, $action, $outcome)';
}

/// Logs [AuditMetadata] entries (e.g. to a secure audit store).
abstract class AuditLogger {
  Future<void> log(AuditMetadata metadata);
}

/// In-memory [AuditLogger] for tests: records every entry.
class InMemoryAuditLogger implements AuditLogger {
  final List<AuditMetadata> entries = [];

  @override
  Future<void> log(AuditMetadata metadata) async => entries.add(metadata);

  /// The most recent entry, or null when none have been logged.
  AuditMetadata? get last => entries.isEmpty ? null : entries.last;

  void clear() => entries.clear();
}

// ============================================================================
// Errors
// ============================================================================

/// Base class for errors raised by [SosShareClient] implementations.
abstract class SosShareException implements Exception {
  const SosShareException({
    required this.message,
    this.isRetryable = false,
    this.statusCode,
  });

  /// Human-readable description of the failure.
  final String message;

  /// True when the operation may be safely retried.
  final bool isRetryable;

  final int? statusCode;

  @override
  String toString() =>
      '$runtimeType: $message${statusCode == null ? '' : ' (HTTP $statusCode)'}';
}

/// The share token is expired. Not retryable until a new token is issued.
class ShareTokenExpiredException extends SosShareException {
  const ShareTokenExpiredException({required super.message})
      : super(isRetryable: false);
}

/// The share token is missing, malformed, or its signature is invalid.
/// Not retryable: retrying with the same token fails the same way.
class ShareTokenInvalidException extends SosShareException {
  const ShareTokenInvalidException({required super.message})
      : super(isRetryable: false);
}

/// Relay transport failure (DNS, socket, timeout). Retryable.
class RelayNetworkException extends SosShareException {
  const RelayNetworkException({required super.message, this.cause})
      : super(isRetryable: true);

  final Object? cause;
}

/// Relay server is temporarily unavailable or rate-limiting (429, 5xx).
/// Retryable after a backoff.
class RelayServerException extends SosShareException {
  const RelayServerException({required super.message, required super.statusCode})
      : super(isRetryable: true);
}

/// Relay client error (400, 401, 403, 404, ...). Not retryable as-is.
class RelayClientException extends SosShareException {
  const RelayClientException({required super.message, required super.statusCode})
      : super(isRetryable: false);
}

/// Maps any error raised by [SosShareClient] to a retryability decision used
/// by retry policies. Unknown errors are treated as non-retryable.
bool isRetryableSosError(Object error) {
  if (error is SosShareException) return error.isRetryable;
  return false;
}

// ============================================================================
// Client
// ============================================================================

/// Delivers SOS alerts and live-trip shares through the masked phone relay.
///
/// Share tokens are verified (signature + expiry) before any relay call, so
/// expired or invalid tokens are rejected with non-retryable errors without
/// touching the relay. Relay transport failures surface as retryable errors.
class SosShareClient {
  SosShareClient({
    required this.signer,
    required this.store,
    required this.relay,
    required this.audit,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final ShareTokenSigner signer;
  final ShareTokenStore store;
  final PhoneRelayClient relay;
  final AuditLogger audit;
  final DateTime Function() _now;

  /// Issues and signs a new share token for [rideId], expiring at [expiresAt].
  ///
  /// [expiresAt] must be after now; the token is persisted through [store]
  /// and an audit entry is recorded.
  Future<ShareToken> issueShareToken({
    required String rideId,
    required String riderId,
    String? driverId,
    required DateTime expiresAt,
    String scope = 'live_trip_share',
  }) async {
    final issuedAt = _now();
    if (!expiresAt.isAfter(issuedAt)) {
      throw ArgumentError('expiresAt must be after now');
    }

    final token = ShareToken(
      token: 'share_${rideId}_${issuedAt.millisecondsSinceEpoch}',
      rideId: rideId,
      riderId: riderId,
      driverId: driverId,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      signature: '',
      scope: scope,
    );
    final signed = token.copyWith(signature: signer.sign(token));
    await store.writeShareToken(signed);
    await _audit(
      'issue_${signed.token}',
      rideId,
      actorId: riderId,
      action: 'token_issue',
      outcome: 'success',
      channel: RelayChannel.push,
    );
    return signed;
  }

  /// Reads [rawToken] from the store and verifies its signature and expiry.
  ///
  /// Throws [ShareTokenExpiredException] when the token is expired and
  /// [ShareTokenInvalidException] when it is missing or mis-signed. Both are
  /// non-retryable: no relay call is made for a bad token.
  Future<ShareToken> resolveShareToken(String rawToken) async {
    final eventId = 'resolve_${_now().millisecondsSinceEpoch}';
    final stored = await store.readShareToken(rawToken);
    if (stored == null) {
      await _audit(eventId, null,
          actorId: 'unknown', action: 'token_resolve',
          outcome: 'invalid_token', channel: RelayChannel.push);
      throw const ShareTokenInvalidException(message: 'Share token not found');
    }

    bool valid = false;
    try {
      valid = signer.verify(stored, now: _now());
    } on SosShareException {
      rethrow;
    } on Exception catch (error) {
      await _audit(eventId, stored.rideId, actorId: 'unknown', action: 'token_resolve',
          outcome: 'invalid_token', channel: RelayChannel.push);
      throw ShareTokenInvalidException(
        message: 'Share token verification failed: $error',
      );
    }

    if (!valid) {
      await _audit(eventId, stored.rideId, actorId: 'unknown', action: 'token_resolve',
          outcome: 'invalid_token', channel: RelayChannel.push);
      throw const ShareTokenInvalidException(message: 'Share token signature invalid');
    }

    if (stored.isExpired(now: _now())) {
      await _audit(eventId, stored.rideId, actorId: 'unknown', action: 'token_resolve',
          outcome: 'expired_token', channel: RelayChannel.push);
      throw ShareTokenExpiredException(
        message: 'Share token expired at ${stored.expiresAt}',
      );
    }

    await _audit(eventId, stored.rideId, actorId: 'unknown', action: 'token_resolve',
        outcome: 'success', channel: RelayChannel.push);
    return stored;
  }

  /// Revokes [token] so it can no longer be resolved or shared.
  Future<void> revokeShareToken(String token) async {
    await store.revokeShareToken(token);
    await _audit('revoke_${_now().millisecondsSinceEpoch}', null,
        actorId: 'unknown', action: 'token_revoke', outcome: 'success',
        channel: RelayChannel.push);
  }

  /// Sends an SOS alert to [to] (masked phone) over [channel].
  ///
  /// Relay transport failures ([RelayNetworkException], [RelayServerException])
  /// are retryable; validation and client errors are not.
  Future<MaskedPhoneRelayResponse> sendSosAlert({
    required MaskedPhone to,
    required String rideId,
    required String actorId,
    required String message,
    RelayChannel channel = RelayChannel.sms,
  }) async {
    final eventId = 'sos_${_now().millisecondsSinceEpoch}';
    final request = MaskedPhoneRelayRequest(
      to: to,
      rideId: rideId,
      channel: channel,
      message: message,
      actorId: actorId,
      metadata: {'action': 'sos_alert'},
    );

    late final MaskedPhoneRelayResponse response;
    try {
      response = await relay.relay(request);
    } on SosShareException {
      rethrow;
    } catch (error) {
      await _audit(eventId, rideId, actorId: actorId, action: 'sos_alert',
          outcome: 'failure', channel: channel);
      rethrow;
    }

    await _audit(eventId, rideId, actorId: actorId, action: 'sos_alert',
        outcome: response.isSuccess ? 'success' : 'failure', channel: channel,
        metadata: {
          'relayId': response.relayId,
          'status': response.status.name,
        });
    return response;
  }

  /// Shares a live trip to [to]. [shareToken] must be valid and unexpired;
  /// expired or invalid tokens are rejected before any relay call.
  Future<MaskedPhoneRelayResponse> shareLiveTrip({
    required MaskedPhone to,
    required String rideId,
    required String actorId,
    required String shareToken,
    String? destinationLabel,
    int? etaMinutes,
    RelayChannel channel = RelayChannel.sms,
  }) async {
    final eventId = 'share_${_now().millisecondsSinceEpoch}';

    // Verify the token before touching the relay: expired or invalid tokens
    // are non-retryable and never generate a relay request.
    await resolveShareToken(shareToken);

    final message =
        'Live trip $rideId${destinationLabel != null ? ' → $destinationLabel' : ''}${etaMinutes != null ? ' (ETA ${etaMinutes}min)' : ''}';
    final request = MaskedPhoneRelayRequest(
      to: to,
      rideId: rideId,
      channel: channel,
      message: message,
      actorId: actorId,
      shareToken: shareToken,
      metadata: {
        if (destinationLabel != null) 'destinationLabel': destinationLabel,
        if (etaMinutes != null) 'etaMinutes': etaMinutes,
      },
    );

    late final MaskedPhoneRelayResponse response;
    try {
      response = await relay.relay(request);
    } on SosShareException {
      rethrow;
    } catch (error) {
      await _audit(eventId, rideId, actorId: actorId, action: 'live_trip_share',
          outcome: 'failure', channel: channel);
      rethrow;
    }

    await _audit(eventId, rideId, actorId: actorId, action: 'live_trip_share',
        outcome: response.isSuccess ? 'success' : 'failure', channel: channel,
        metadata: {
          'relayId': response.relayId,
          'status': response.status.name,
        });
    return response;
  }

  Future<void> _audit(String eventId, String? rideId,
      {required String actorId,
      required String action,
      required String outcome,
      required RelayChannel channel,
      Map<String, dynamic>? metadata}) async {
    await audit.log(AuditMetadata(
      eventId: eventId,
      actorId: actorId,
      rideId: rideId,
      action: action,
      occurredAt: _now(),
      outcome: outcome,
      channel: channel,
      metadata: metadata ?? const {},
    ));
  }
}

RelayChannel _relayChannel(dynamic value) {
  switch (value.toString().toLowerCase()) {
    case 'sms':
      return RelayChannel.sms;
    case 'voice':
      return RelayChannel.voice;
    case 'push':
    default:
      return RelayChannel.push;
  }
}

RelayStatus _relayStatus(dynamic value) {
  switch (value.toString().toLowerCase()) {
    case 'delivered':
      return RelayStatus.delivered;
    case 'queued':
      return RelayStatus.queued;
    case 'failed':
      return RelayStatus.failed;
    case 'blocked':
    default:
      return RelayStatus.blocked;
  }
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value == null) return null;
  if (value is Map<String, dynamic>) return value;
  try {
    return Map<String, dynamic>.from(value as Map);
  } on Exception {
    return null;
  }
}

bool _mapContentEqual(Map<String, dynamic> a, Map<String, dynamic> b) {
  if (a.length != b.length) return false;
  return a.entries.every((e) => b[e.key] == e.value);
}

int _mapContentHashCode(Map<String, dynamic> map) {
  var hash = 0;
  for (final entry in map.entries) {
    hash = Object.hash(hash, entry.key, entry.value);
  }
  return hash;
}
