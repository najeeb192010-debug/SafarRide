/// Push notification adapter for SafarRide (Karachi launch).
///
/// Contract-first: raw FCM (Android) and APNs (iOS) payloads are parsed into a
/// normalized [PushPayload], deduplicated by [PushPayload.eventId], then routed
/// to dispatch-offer or ride-state-change handling. Foreground and background
/// presentation are handled through an injected [PushPresentationContract]
/// with a configurable fallback when presentation cannot complete.
///
/// No push credentials, sender IDs, APNs auth keys, or registration tokens are
/// hardcoded here. Parsing, routing, deduplication storage, presentation, and
/// the clock are all injected through the constructor.
library;

import 'dart:async';

// ============================================================================
// Normalized push payload
// ============================================================================

/// Origin platform of a raw push payload.
enum PushSource {
  /// Firebase Cloud Messaging (Android).
  fcm,
  /// Apple Push Notification service (iOS).
  apns,
}

/// Type of domain action a push asks the app to take.
enum PushEventType {
  /// A new dispatch offer for the driver (open the ride offer screen).
  dispatchOffer,
  /// A ride state transition (update ride tracking UI).
  rideStateChange,
  /// System/maintenance message (no UI action required).
  system,
  /// Type could not be determined from the payload.
  unknown,
}

/// A normalized push payload, independent of the FCM/APNs wire format.
class PushPayload {
  const PushPayload({
    required this.eventId,
    required this.type,
    required this.title,
    required this.body,
    required this.source,
    this.rideId,
    this.offerId,
    this.fromState,
    this.toState,
    this.sentAt,
    this.data = const {},
  });

  /// Server-generated id used for deduplication. Must be non-empty.
  final String eventId;
  final PushEventType type;
  final String title;
  final String body;
  final PushSource source;
  final String? rideId;
  /// Dispatch offer id, set when [type] is [PushEventType.dispatchOffer].
  final String? offerId;
  /// Ride state before the transition, set when [type] is
  /// [PushEventType.rideStateChange].
  final String? fromState;
  /// Ride state after the transition, set when [type] is
  /// [PushEventType.rideStateChange].
  final String? toState;
  final DateTime? sentAt;
  final Map<String, dynamic> data;

  PushPayload copyWith({
    String? eventId,
    PushEventType? type,
    String? title,
    String? body,
    PushSource? source,
    String? rideId,
    String? offerId,
    String? fromState,
    String? toState,
    DateTime? sentAt,
    Map<String, dynamic>? data,
  }) {
    return PushPayload(
      eventId: eventId ?? this.eventId,
      type: type ?? this.type,
      title: title ?? this.title,
      body: body ?? this.body,
      source: source ?? this.source,
      rideId: rideId ?? this.rideId,
      offerId: offerId ?? this.offerId,
      fromState: fromState ?? this.fromState,
      toState: toState ?? this.toState,
      sentAt: sentAt ?? this.sentAt,
      data: data ?? this.data,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'eventId': eventId,
      'type': type.name,
      'title': title,
      'body': body,
      'source': source.name,
      'rideId': rideId,
      'offerId': offerId,
      'fromState': fromState,
      'toState': toState,
      'sentAt': sentAt?.toIso8601String(),
      'data': data,
    };
  }

  factory PushPayload.fromJson(Map<String, dynamic> json) {
    return PushPayload(
      eventId: json['eventId'] ?? '',
      type: _eventType(json['type']),
      title: json['title'] ?? '',
      body: json['body'] ?? '',
      source: json['source'] == 'apns' ? PushSource.apns : PushSource.fcm,
      rideId: json['rideId'],
      offerId: json['offerId'],
      fromState: json['fromState'],
      toState: json['toState'],
      sentAt: _parseTime(json['sentAt']),
      data: _asMap(json['data']) ?? const {},
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PushPayload &&
        other.eventId == eventId &&
        other.type == type &&
        other.title == title &&
        other.body == body &&
        other.source == source &&
        other.rideId == rideId &&
        other.offerId == offerId &&
        other.fromState == fromState &&
        other.toState == toState &&
        other.sentAt == sentAt &&
        _mapContentEqual(other.data, data);
  }

  @override
  int get hashCode => Object.hash(
      eventId, type, title, body, source, rideId, offerId, fromState, toState,
      sentAt, _mapContentHashCode(data));

  @override
  String toString() => 'PushPayload($eventId, $type, $source)';

  static PushEventType _eventType(dynamic value) {
    final s = (value ?? '').toString().toLowerCase().trim();
    switch (s) {
      case 'dispatch_offer' || 'offer' || 'dispatch':
        return PushEventType.dispatchOffer;
      case 'ride_state_change' || 'state_change' || 'ride':
        return PushEventType.rideStateChange;
      case 'system' || 'maintenance':
        return PushEventType.system;
      default:
        return PushEventType.unknown;
    }
  }

  static DateTime? _parseTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    return DateTime.tryParse(value.toString().trim());
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    try {
      return Map<String, dynamic>.from(value as Map);
    } on Exception {
      return null;
    }
  }

  static bool _mapContentEqual(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (a.length != b.length) return false;
    return a.entries.every((e) => b[e.key] == e.value);
  }

  static int _mapContentHashCode(Map<String, dynamic> map) {
    var hash = 0;
    for (final entry in map.entries) {
      hash = Object.hash(hash, entry.key, entry.value);
    }
    return hash;
  }
}

// ============================================================================
// Errors
// ============================================================================

/// Base class for errors raised by [PushNotificationAdapter] implementations.
abstract class PushNotificationException implements Exception {
  const PushNotificationException({
    required this.message,
    this.isRetryable = false,
  });

  /// Human-readable description of the failure.
  final String message;

  /// True when the operation may be safely retried.
  final bool isRetryable;

  @override
  String toString() => '$runtimeType: $message';
}

/// The raw payload could not be parsed (malformed or missing [eventId]).
/// Not retryable: retrying with the same payload fails the same way.
class PushParseException extends PushNotificationException {
  const PushParseException({required super.message}) : super(isRetryable: false);
}

/// Delivery or presentation failed and may succeed on retry (transport,
/// transient platform failure).
class PushDeliveryException extends PushNotificationException {
  const PushDeliveryException({required super.message, this.cause})
      : super(isRetryable: true);

  final Object? cause;
}

/// Maps any error raised by the push adapter to a retryability decision used
/// by retry policies. Unknown errors are treated as non-retryable.
bool isRetryablePushError(Object error) {
  if (error is PushNotificationException) return error.isRetryable;
  return false;
}

// ============================================================================
// Parser contract
// ============================================================================

/// Parses raw FCM/APNs payload maps into a normalized [PushPayload].
///
/// Implementations translate platform-specific wire formats; they never
/// touch the network and never see push credentials.
abstract class PushPayloadParser {
  /// Parses [raw] received from [source].
  ///
  /// Throws [PushParseException] when the payload is malformed or missing a
  /// required field such as [PushPayload.eventId].
  PushPayload parse(Map<String, dynamic> raw, {required PushSource source});
}

/// Default [PushPayloadParser] for FCM and APNs wire formats.
///
/// Handles FCM data messages and notification messages (flat or wrapped in
/// `message`) and APNs payloads with `aps.alert` (string or dictionary) plus
/// custom top-level fields. All field names are wire-format conventions,
/// not secrets.
class DefaultPushPayloadParser implements PushPayloadParser {
  @override
  PushPayload parse(Map<String, dynamic> raw, {required PushSource source}) {
    switch (source) {
      case PushSource.fcm:
        return _parseFcm(raw);
      case PushSource.apns:
        return _parseApns(raw);
    }
  }

  static PushPayload _parseFcm(Map<String, dynamic> raw) {
    final message = _asMap(raw['message']) ?? raw;
    final data = _asMap(message['data']) ?? <String, dynamic>{};
    final notification = _asMap(message['notification']) ?? <String, dynamic>{};

    final rawEventId =
        data['eventId'] ?? data['event_id'] ?? message['eventId'] ?? raw['eventId'];
    if (rawEventId == null || rawEventId is! String || rawEventId.isEmpty) {
      throw const PushParseException(message: 'FCM payload missing eventId');
    }

    final rawType =
        data['type'] ?? data['eventType'] ?? message['type'] ?? 'unknown';
    final title = (notification['title'] ??
            data['title'] ??
            message['title'] ??
            'SafarRide')
        .toString();
    final body = (notification['body'] ?? data['body'] ?? message['body'] ?? '')
        .toString();

    return PushPayload(
      eventId: rawEventId,
      type: _eventType(rawType),
      title: title,
      body: body,
      source: PushSource.fcm,
      rideId: data['rideId'] ?? message['rideId'],
      offerId: data['offerId'] ?? data['offer_id'] ?? message['offerId'],
      fromState: data['fromState'] ?? message['fromState'],
      toState: data['toState'] ?? message['toState'],
      sentAt: _parseTime(data['sentAt'] ??
          message['sentAt'] ??
          message['sentTime'] ??
          raw['sentAt'] ??
          raw['sentTime']),
      data: Map<String, dynamic>.from(data),
    );
  }

  static PushPayload _parseApns(Map<String, dynamic> raw) {
    final aps = _asMap(raw['aps']) ?? <String, dynamic>{};
    final alert = _asMap(aps['alert']);

    String? title;
    String? body;
    if (alert == null) {
      final alertString = aps['alert'];
      if (alertString != null) {
        title = 'SafarRide';
        body = alertString.toString();
      }
    } else {
      title = (alert['title'] ?? 'SafarRide').toString();
      body = (alert['body'] ?? '').toString();
    }

    final rawEventId =
        raw['event-id'] ?? raw['eventId'] ?? aps['event-id'] ?? aps['eventId'];
    if (rawEventId == null || rawEventId is! String || rawEventId.isEmpty) {
      throw const PushParseException(message: 'APNs payload missing eventId');
    }

    final custom = Map<String, dynamic>.from(raw)..remove('aps');

    return PushPayload(
      eventId: rawEventId,
      type: _eventType(raw['type'] ?? aps['type']),
      title: title ?? 'SafarRide',
      body: body ?? '',
      source: PushSource.apns,
      rideId: raw['ride-id'] ?? raw['rideId'],
      offerId: raw['offer-id'] ?? raw['offerId'],
      fromState: raw['from-state'] ?? raw['fromState'],
      toState: raw['to-state'] ?? raw['toState'],
      sentAt:
          _parseTime(raw['sent-at'] ?? raw['sentAt'] ?? raw['timestamp']),
      data: custom,
    );
  }

  static PushEventType _eventType(dynamic value) {
    final s = (value ?? '').toString().toLowerCase().trim();
    switch (s) {
      case 'dispatch_offer' || 'offer' || 'dispatch':
        return PushEventType.dispatchOffer;
      case 'ride_state_change' || 'state_change' || 'ride':
        return PushEventType.rideStateChange;
      case 'system' || 'maintenance':
        return PushEventType.system;
      default:
        return PushEventType.unknown;
    }
  }

  static DateTime? _parseTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    return DateTime.tryParse(value.toString().trim());
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    try {
      return Map<String, dynamic>.from(value as Map);
    } on Exception {
      return null;
    }
  }
}

/// Fake [PushPayloadParser] for tests: returns a configured payload or throws.
class FakePushPayloadParser implements PushPayloadParser {
  FakePushPayloadParser({this.payload, this.error});

  /// Payload returned by [parse], or the default system payload when null.
  PushPayload? payload;

  /// Error thrown by [parse], when set.
  final Object? error;

  /// Last raw payload received by [parse] (test assertions).
  Map<String, dynamic>? lastRaw;

  /// Last source received by [parse] (test assertions).
  PushSource? lastSource;

  /// Number of [parse] calls.
  int calls = 0;

  @override
  PushPayload parse(Map<String, dynamic> raw, {required PushSource source}) {
    calls++;
    lastRaw = raw;
    lastSource = source;
    if (error != null) throw error!;
    return payload ??
        const PushPayload(
          eventId: 'evt_fake',
          type: PushEventType.system,
          title: 'SafarRide',
          body: '',
          source: PushSource.fcm,
        );
  }
}

// ============================================================================
// Routing contract
// ============================================================================

/// Outcome of routing one push payload to a domain handler.
enum PushRouteAction {
  /// The push was routed and handled.
  handled,
  /// The push was a duplicate eventId and was ignored.
  duplicated,
  /// The push could not be handled (parse error, unknown type).
  ignored,
  /// Handling was deferred to a later retry.
  deferred,
}

/// Result of handling one incoming push.
class PushHandlingResult {
  const PushHandlingResult({
    required this.payload,
    required this.action,
    this.reason,
    this.error,
    this.presented = false,
  });

  final PushPayload payload;
  final PushRouteAction action;
  final String? reason;
  final Object? error;
  final bool presented;

  bool get isHandled => action == PushRouteAction.handled;
  bool get isDuplicate => action == PushRouteAction.duplicated;
  bool get isIgnored => action == PushRouteAction.ignored;
  bool get isDeferred => action == PushRouteAction.deferred;

  PushHandlingResult copyWith({
    PushPayload? payload,
    PushRouteAction? action,
    String? reason,
    Object? error,
    bool? presented,
  }) {
    return PushHandlingResult(
      payload: payload ?? this.payload,
      action: action ?? this.action,
      reason: reason ?? this.reason,
      error: error ?? this.error,
      presented: presented ?? this.presented,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PushHandlingResult &&
        other.payload == payload &&
        other.action == action &&
        other.reason == reason &&
        other.error == error &&
        other.presented == presented;
  }

  @override
  int get hashCode => Object.hash(payload, action, reason, error, presented);

  @override
  String toString() =>
      'PushHandlingResult($action, presented=$presented)';
}

/// Routes a parsed push to dispatch-offer or ride-state-change handling.
///
/// Implementations own the UI/domain wiring (open offer screen, update
/// tracking state); they never touch push transports.
abstract class PushDispatchRouter {
  /// Handles a dispatch-offer push.
  Future<PushHandlingResult> routeOffer(PushPayload payload);

  /// Handles a ride state-change push.
  Future<PushHandlingResult> routeStateChange(PushPayload payload);
}

/// Fake [PushDispatchRouter] for tests: records routed payloads.
class FakePushDispatchRouter implements PushDispatchRouter {
  FakePushDispatchRouter({
    this.offerResult,
    this.stateChangeResult,
    this.errorOnOffer,
    this.errorOnStateChange,
  });

  final List<PushPayload> offered = [];
  final List<PushPayload> stateChanged = [];
  final PushHandlingResult? offerResult;
  final PushHandlingResult? stateChangeResult;
  final Object? errorOnOffer;
  final Object? errorOnStateChange;

  @override
  Future<PushHandlingResult> routeOffer(PushPayload payload) async {
    offered.add(payload);
    if (errorOnOffer != null) throw errorOnOffer!;
    return offerResult ??
        PushHandlingResult(
          payload: payload,
          action: PushRouteAction.handled,
          reason: 'dispatch offer routed',
        );
  }

  @override
  Future<PushHandlingResult> routeStateChange(PushPayload payload) async {
    stateChanged.add(payload);
    if (errorOnStateChange != null) throw errorOnStateChange!;
    return stateChangeResult ??
        PushHandlingResult(
          payload: payload,
          action: PushRouteAction.handled,
          reason: 'ride state change routed',
        );
  }
}

// ============================================================================
// Foreground / background presentation contract
// ============================================================================

/// Presents a push to the user depending on whether the app is foregrounded.
abstract class PushPresentationContract {
  /// App is in the foreground: show inline or update the active UI.
  Future<void> presentForeground(PushPayload payload);

  /// App is backgrounded or terminated: enqueue for later display.
  Future<void> presentBackground(PushPayload payload);
}

/// What the adapter does when presentation fails.
enum PushFallbackStrategy {
  /// Silently ignore presentation failures.
  ignore,
  /// Keep the payload for later retry/display ([deferredPayloads]).
  storeForLater,
  /// Surface a minimal in-app alert once through [PushFallbackContract].
  alertOnce,
}

/// Fallback invoked when presentation fails and
/// [PushFallbackStrategy.alertOnce] is configured.
abstract class PushFallbackContract {
  Future<void> onFallback(
    PushPayload payload,
    PushSource source,
    bool isForeground,
    Object error,
  );
}

/// Fake [PushPresentationContract] for tests: records presented payloads.
class FakePushPresentationContract implements PushPresentationContract {
  FakePushPresentationContract({this.error});

  final List<PushPayload> foreground = [];
  final List<PushPayload> background = [];
  final Object? error;

  @override
  Future<void> presentForeground(PushPayload payload) async {
    foreground.add(payload);
    if (error != null) throw error!;
  }

  @override
  Future<void> presentBackground(PushPayload payload) async {
    background.add(payload);
    if (error != null) throw error!;
  }
}

// ============================================================================
// Deduplication by eventId
// ============================================================================

/// Remembers processed push eventIds so a duplicate delivery is handled once.
abstract class PushEventDedupStore {
  /// True when [eventId] was already processed within its retention window.
  Future<bool> isSeen(String eventId);

  /// Marks [eventId] as processed, expiring after [expiresAt] when provided.
  Future<void> markSeen(String eventId, {DateTime? expiresAt});

  /// Number of eventIds currently remembered (tests and observability).
  int get seenCount;
}

/// In-memory [PushEventDedupStore] with a configurable default TTL.
class InMemoryPushEventDedupStore implements PushEventDedupStore {
  InMemoryPushEventDedupStore({this.defaultTtl = const Duration(days: 7)});

  /// Default retention for a marked eventId.
  final Duration defaultTtl;
  final Map<String, DateTime> _seen = {};

  @override
  int get seenCount => _seen.length;

  @override
  Future<bool> isSeen(String eventId) async {
    final expiry = _seen[eventId];
    if (expiry == null) return false;
    if (DateTime.now().isAfter(expiry)) {
      _seen.remove(eventId);
      return false;
    }
    return true;
  }

  @override
  Future<void> markSeen(String eventId, {DateTime? expiresAt}) async {
    _seen[eventId] = expiresAt ?? DateTime.now().add(defaultTtl);
  }

  /// Forgets every remembered eventId (tests).
  void clear() => _seen.clear();
}

// ============================================================================
// Adapter
// ============================================================================

/// Adapts raw FCM/APNs pushes into domain actions for SafarRide.
///
/// For each incoming push:
///   1. Parse the raw payload via [parser] ([PushParseException] →
///      [PushRouteAction.ignored], non-retryable).
///   2. Reject duplicates by [PushPayload.eventId] via [dedupStore]
///      ([PushRouteAction.duplicated]).
///   3. Route dispatch offers and ride state changes via [router].
///   4. Present per [isForeground]; on presentation failure apply
///      [fallbackStrategy].
///
/// Router errors propagate to the caller; they are domain errors, not push
/// transport errors.
class PushNotificationAdapter {
  PushNotificationAdapter({
    required this.parser,
    required this.router,
    required this.dedupStore,
    required this.presentation,
    this.fallbackStrategy = PushFallbackStrategy.storeForLater,
    this.fallback,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final PushPayloadParser parser;
  final PushDispatchRouter router;
  final PushEventDedupStore dedupStore;
  final PushPresentationContract presentation;
  final PushFallbackStrategy fallbackStrategy;
  final PushFallbackContract? fallback;
  final DateTime Function() _now;

  /// Payloads deferred by [PushFallbackStrategy.storeForLater] (or alertOnce)
  /// when presentation fails. Read-only for tests and observability.
  List<PushPayload> get deferredPayloads => List.unmodifiable(_deferred);
  final List<PushPayload> _deferred = [];

  /// Handles one raw push received from FCM or APNs.
  ///
  /// Returns a [PushHandlingResult] describing whether the push was handled,
  /// duplicated, or ignored, and whether it was presented to the user.
  Future<PushHandlingResult> handleIncoming({
    required Map<String, dynamic> rawPayload,
    required PushSource source,
    required bool isForeground,
  }) async {
    PushPayload payload;
    try {
      payload = parser.parse(rawPayload, source: source);
    } on PushNotificationException catch (error) {
      return _ignored(source, error.message, error);
    } catch (error) {
      return _ignored(
        source,
        'Unexpected parse failure',
        PushDeliveryException(
          message: 'Unexpected parse failure: $error',
          cause: error,
        ),
      );
    }

    // Deduplicate by eventId: the same eventId is handled exactly once.
    if (await dedupStore.isSeen(payload.eventId)) {
      return PushHandlingResult(
        payload: payload,
        action: PushRouteAction.duplicated,
        reason: 'Duplicate eventId ${payload.eventId} already handled',
      );
    }
    await dedupStore.markSeen(payload.eventId,
        expiresAt: _now().add(const Duration(days: 7)));

    // Route to the domain handler.
    final routed = switch (payload.type) {
      PushEventType.dispatchOffer => await router.routeOffer(payload),
      PushEventType.rideStateChange => await router.routeStateChange(payload),
      PushEventType.system || PushEventType.unknown =>
          PushHandlingResult(
            payload: payload,
            action: PushRouteAction.handled,
            reason: '${payload.type.name} event recorded',
          ),
    };

    // Present according to foreground/background state.
    bool presented = false;
    try {
      if (isForeground) {
        await presentation.presentForeground(payload);
      } else {
        await presentation.presentBackground(payload);
      }
      presented = true;
    } on Object catch (error) {
      presented = false;
      switch (fallbackStrategy) {
        case PushFallbackStrategy.ignore:
          break;
        case PushFallbackStrategy.storeForLater:
          _deferred.add(payload);
          break;
        case PushFallbackStrategy.alertOnce:
          if (fallback != null) {
            await fallback!.onFallback(payload, source, isForeground, error);
          }
          _deferred.add(payload);
          break;
      }
    }

    return routed.copyWith(presented: presented);
  }

  PushHandlingResult _ignored(PushSource source, String reason, [Object? error]) {
    return PushHandlingResult(
      payload: PushPayload(
        eventId: '',
        type: PushEventType.unknown,
        title: '',
        body: '',
        source: source,
      ),
      action: PushRouteAction.ignored,
      reason: reason,
      error: error,
    );
  }

  /// Clears deferred payloads (tests).
  void clearDeferred() => _deferred.clear();
}
