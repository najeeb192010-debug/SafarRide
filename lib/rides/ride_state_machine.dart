/// Ride lifecycle state machine for SafarRide.
///
/// A single ride is driven through its lifecycle by applying [RideEvent]s in
/// monotonic [RideEvent.sequence] order:
///
///   requested --accept--> accepted --arrive--> arrived --startTrip-->
///   ongoing --completeTrip--> completed
///
///   requested/accepted/arrived/ongoing --cancel--> cancelled
///   requested/accepted/arrived           --expire-->   expired
///
/// `completed`, `cancelled` and `expired` are terminal: no further
/// transitions are accepted once reached.
///
/// Application is idempotent per [RideEvent.eventId] and rejects
/// out-of-order [RideEvent.sequence] values. Persistence and delivery are
/// pluggable through [RideStateStore] and [RideEventSender], which makes the
/// machine usable offline and safe to restore after an app kill.
library;

import 'dart:math' as math;

/// The lifecycle states of a ride.
enum RideState {
  requested,
  accepted,
  arrived,
  ongoing,
  completed,
  cancelled,
  expired,
}

/// Actions that drive ride transitions.
enum RideAction {
  accept,
  arrive,
  startTrip,
  completeTrip,
  cancel,
  expire,
}

/// Outcome of [RideStateMachine.apply].
enum ApplyOutcome {
  /// The event was accepted, the ride transitioned, and the event was
  /// delivered to the server.
  applied,

  /// The event was applied locally but delivery failed; it was queued for
  /// reconnect replay via [RideStateMachine.flushQueue].
  queued,

  /// The [RideEvent.eventId] was already processed for this ride; ignored to
  /// guarantee idempotent application.
  duplicateIgnored,

  /// The [RideEvent.sequence] was not strictly greater than the last applied
  /// sequence; ignored to guarantee monotonic ordering.
  outOfOrderIgnored,

  /// The action is not valid for the current state (including transitions out
  /// of terminal states); the ride is unchanged.
  rejected,
}

/// A ride lifecycle event produced by the driver/passenger app or the server.
class RideEvent {
  /// Client-generated idempotency key. Each [eventId] is applied at most once
  /// per ride; repeats are reported as [ApplyOutcome.duplicateIgnored].
  final String eventId;

  /// Monotonic sequence number. Must be strictly greater than the last
  /// applied sequence for the ride; otherwise
  /// [ApplyOutcome.outOfOrderIgnored].
  final int sequence;

  /// The lifecycle action to apply.
  final RideAction action;

  /// When the action occurred (client clock or server timestamp).
  final DateTime occurredAt;

  /// The actor that triggered the action (driver or passenger), if known.
  final String? actorId;

  /// Optional payload carried by the event.
  final Map<String, dynamic>? metadata;

  const RideEvent({
    required this.eventId,
    required this.sequence,
    required this.action,
    required this.occurredAt,
    this.actorId,
    this.metadata,
  });

  RideEvent copyWith({
    String? eventId,
    int? sequence,
    RideAction? action,
    DateTime? occurredAt,
    String? actorId,
    Map<String, dynamic>? metadata,
  }) {
    return RideEvent(
      eventId: eventId ?? this.eventId,
      sequence: sequence ?? this.sequence,
      action: action ?? this.action,
      occurredAt: occurredAt ?? this.occurredAt,
      actorId: actorId ?? this.actorId,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'eventId': eventId,
      'sequence': sequence,
      'action': action.name,
      'occurredAt': occurredAt.toIso8601String(),
      'actorId': actorId,
      'metadata': metadata,
    };
  }

  factory RideEvent.fromJson(Map<String, dynamic> json) {
    return RideEvent(
      eventId: json['eventId'] ?? '',
      sequence: (json['sequence'] ?? 0) as int,
      action: RideAction.values.firstWhere(
        (e) => e.name == json['action'],
        orElse: () => RideAction.accept,
      ),
      occurredAt:
          DateTime.tryParse(json['occurredAt'] ?? '') ?? DateTime.now(),
      actorId: json['actorId'],
      metadata: json['metadata'],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RideEvent &&
        other.eventId == eventId &&
        other.sequence == sequence &&
        other.action == action &&
        other.occurredAt == occurredAt;
  }

  @override
  int get hashCode =>
      eventId.hashCode ^ sequence.hashCode ^ action.hashCode ^ occurredAt.hashCode;

  @override
  String toString() => 'RideEvent($eventId, seq=$sequence, $action)';
}

/// Persisted snapshot of a ride's state machine.
///
/// Saved to [RideStateStore] after every accepted event so the machine can be
/// restored after an app kill via [RideStateMachine.initRide].
class RideSnapshot {
  final String rideId;
  final RideState state;
  final int lastSequence;
  final Set<String> processedEventIds;
  final DateTime updatedAt;
  /// When each action was last applied, keyed by [RideAction.name].
  final Map<String, DateTime> actionTimes;

  RideSnapshot({
    required this.rideId,
    required this.state,
    required this.lastSequence,
    required this.processedEventIds,
    required this.updatedAt,
    this.actionTimes = const {},
  });

  RideSnapshot copyWith({
    String? rideId,
    RideState? state,
    int? lastSequence,
    Set<String>? processedEventIds,
    DateTime? updatedAt,
    Map<String, DateTime>? actionTimes,
  }) {
    return RideSnapshot(
      rideId: rideId ?? this.rideId,
      state: state ?? this.state,
      lastSequence: lastSequence ?? this.lastSequence,
      processedEventIds: processedEventIds ?? this.processedEventIds,
      updatedAt: updatedAt ?? this.updatedAt,
      actionTimes: actionTimes ?? this.actionTimes,
    );
  }

  Map<String, dynamic> toJson() {
    final ids = processedEventIds.toList()..sort();
    return {
      'rideId': rideId,
      'state': state.name,
      'lastSequence': lastSequence,
      'processedEventIds': ids,
      'updatedAt': updatedAt.toIso8601String(),
      'actionTimes': actionTimes.map(
        (key, value) => MapEntry(key, value.toIso8601String()),
      ),
    };
  }

  factory RideSnapshot.fromJson(Map<String, dynamic> json) {
    return RideSnapshot(
      rideId: json['rideId'] ?? '',
      state: RideState.values.firstWhere(
        (e) => e.name == json['state'],
        orElse: () => RideState.requested,
      ),
      lastSequence: (json['lastSequence'] ?? 0) as int,
      processedEventIds: Set<String>.from(json['processedEventIds'] ?? const []),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] ?? '') ?? DateTime.now(),
      actionTimes: (json['actionTimes'] as Map? ?? <String, String>{})
          .map(
            (key, value) => MapEntry(
              key as String,
              DateTime.tryParse(value as String? ?? '') ?? DateTime.now(),
            ),
          ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RideSnapshot &&
        other.rideId == rideId &&
        other.state == state &&
        other.lastSequence == lastSequence &&
        other.processedEventIds == processedEventIds &&
        other.updatedAt == updatedAt &&
        other.actionTimes == actionTimes;
  }

  @override
  int get hashCode {
    return Object.hash(
      rideId,
      state,
      lastSequence,
      processedEventIds,
      updatedAt,
      actionTimes,
    );
  }

  @override
  String toString() =>
      'RideSnapshot($rideId, $state, lastSequence=$lastSequence)';
}

/// Thrown by [RideEventSender] when delivery fails transiently (for example
/// a network error). The event stays in the offline queue and is retried on
/// the next [RideStateMachine.flushQueue].
class TransientSendException implements Exception {
  final String? reason;

  TransientSendException([this.reason]);

  @override
  String toString() =>
      'TransientSendException${reason != null ? ': $reason' : ''}';
}

/// Persists and loads [RideSnapshot]s keyed by ride id.
///
/// Implementations may wrap SharedPreferences, Cloud Firestore, SQLite, etc.
abstract class RideStateStore {
  /// Loads the snapshot for [rideId], or `null` if none has been persisted.
  Future<RideSnapshot?> loadSnapshot(String rideId);

  /// Persists [snapshot] for [rideId].
  Future<void> saveSnapshot(String rideId, RideSnapshot snapshot);
}

/// Delivers [RideEvent]s to the server.
///
/// Implementations may throw (typically [TransientSendException]) when
/// delivery cannot complete. The machine keeps such events in its offline
/// queue and retries them on reconnect.
abstract class RideEventSender {
  /// Sends [event] to the server. Throws on transient failure.
  Future<void> sendEvent(RideEvent event);
}

/// Result of [RideStateMachine.flushQueue].
class FlushResult {
  /// Events successfully delivered during the flush, in send order.
  final List<RideEvent> flushed;

  /// Events still queued after the flush, in ascending sequence order.
  final List<RideEvent> remaining;

  /// True if the flush stopped early because a delivery failed transiently.
  /// The failed event and everything after it stay in [remaining].
  final bool stoppedEarly;

  const FlushResult({
    required this.flushed,
    required this.remaining,
    this.stoppedEarly = false,
  });
}

/// Single-ride state machine.
///
/// All mutations go through [apply], which is idempotent
/// ([RideEvent.eventId]) and sequence-ordered ([RideEvent.sequence]).
/// Accepted events are persisted to [store] and delivered through [sender];
/// events that fail delivery are queued and replayed by [flushQueue].
///
/// Call [initRide] before any other method.
class RideStateMachine {
  final RideStateStore store;
  final RideEventSender sender;
  final String rideId;

  RideStateMachine({
    required this.store,
    required this.sender,
    required this.rideId,
  });

  RideSnapshot? _snapshot;
  final List<RideEvent> _pending = [];

  /// Current lifecycle state. Throws if [initRide] has not been called.
  RideState get state {
    _requireInitialized();
    return _snapshot!.state;
  }

  /// Last applied (monotonic) sequence number.
  int get lastSequence {
    _requireInitialized();
    return _snapshot!.lastSequence;
  }

  /// Idempotency keys of all events applied so far.
  Set<String> get processedEventIds {
    _requireInitialized();
    return _snapshot!.processedEventIds;
  }

  /// Events applied locally but not yet delivered to the server, in ascending
  /// sequence order.
  List<RideEvent> get pendingQueue => List.unmodifiable(_pending);

  /// The persisted snapshot (available after [initRide]).
  RideSnapshot get snapshot {
    _requireInitialized();
    return _snapshot!;
  }

  void _requireInitialized() {
    if (_snapshot == null) {
      throw StateError(
        'RideStateMachine (rideId: $rideId) has not been initialized. '
        'Call initRide() before applying events.',
      );
    }
  }

  /// Restores the persisted [RideSnapshot] for [rideId], or creates the
  /// initial [initialState] ride when nothing has been persisted.
  ///
  /// This is the app-kill recovery entry point: after a restart, a new machine
  /// instance loads the last persisted snapshot and continues from there.
  Future<void> initRide({RideState initialState = RideState.requested}) async {
    final stored = await store.loadSnapshot(rideId);
    _snapshot = stored ??
        RideSnapshot(
          rideId: rideId,
          state: initialState,
          lastSequence: 0,
          processedEventIds: const {},
          updatedAt: DateTime.now(),
        );
    if (stored == null) {
      await store.saveSnapshot(rideId, _snapshot!);
    }
  }

  /// Applies [event] to the ride.
  ///
  /// Returns:
  ///  * [ApplyOutcome.applied] — transition applied and event delivered.
  ///  * [ApplyOutcome.queued] — transition applied locally but delivery
  ///    failed; the event is queued for [flushQueue].
  ///  * [ApplyOutcome.duplicateIgnored] — [eventId] was already processed.
  ///  * [ApplyOutcome.outOfOrderIgnored] — [sequence] is not strictly greater
  ///    than the last applied sequence.
  ///  * [ApplyOutcome.rejected] — the action is invalid for the current state
  ///    (including transitions out of terminal states).
  Future<ApplyOutcome> apply(RideEvent event) async {
    _requireInitialized();

    if (_snapshot!.processedEventIds.contains(event.eventId)) {
      return ApplyOutcome.duplicateIgnored;
    }

    if (event.sequence <= _snapshot!.lastSequence) {
      return ApplyOutcome.outOfOrderIgnored;
    }

    final next = _nextState(_snapshot!.state, event.action);
    if (next == null) {
      return ApplyOutcome.rejected;
    }

    _snapshot = _snapshot!.copyWith(
      state: next,
      lastSequence: event.sequence,
      processedEventIds: {..._snapshot!.processedEventIds, event.eventId},
      actionTimes: {
        ..._snapshot!.actionTimes,
        event.action.name: event.occurredAt,
      },
      updatedAt: event.occurredAt,
    );
    await store.saveSnapshot(rideId, _snapshot!);

    try {
      await sender.sendEvent(event);
      return ApplyOutcome.applied;
    } catch (_) {
      _pending.add(event);
      return ApplyOutcome.queued;
    }
  }

  /// Replays queued events to the server in ascending sequence order.
  ///
  /// Stops at the first transient delivery failure and keeps the failed event
  /// (plus everything after it) in the queue for the next attempt.
  Future<FlushResult> flushQueue() async {
    _requireInitialized();
    if (_pending.isEmpty) {
      return const FlushResult(
        flushed: [],
        remaining: [],
        stoppedEarly: false,
      );
    }

    final ordered = List<RideEvent>.from(_pending)
      ..sort((a, b) => a.sequence.compareTo(b.sequence));

    final flushed = <RideEvent>[];
    var stoppedEarly = false;

    for (final event in ordered) {
      try {
        await sender.sendEvent(event);
        flushed.add(event);
      } catch (_) {
        stoppedEarly = true;
        break;
      }
    }

    final delivered = Set<String>.from(flushed.map((e) => e.eventId));
    _pending.removeWhere((e) => delivered.contains(e.eventId));

    return FlushResult(
      flushed: List.unmodifiable(flushed),
      remaining: List.unmodifiable(_pending),
      stoppedEarly: stoppedEarly,
    );
  }

  /// Merges a server-owned snapshot into the local machine.
  ///
  /// * [processedEventIds] from [serverSnapshot] are merged into the local
  ///   processed ids (idempotency convergence after reconnect).
  /// * [lastSequence] is raised to `max(local, server)` and never regressed,
  ///   so an older server snapshot cannot move the local cursor backward.
  ///
  /// The local [state] is intentionally not overwritten: the local machine
  /// remains the authority over transitions until new events are applied. The
  /// merged snapshot is persisted and returned.
  Future<RideSnapshot> reconcileServerSnapshot(
    RideSnapshot serverSnapshot,
  ) async {
    _requireInitialized();
    final mergedIds = <String>{
      ..._snapshot!.processedEventIds,
      ...serverSnapshot.processedEventIds
    };
    final mergedSequence =
        math.max(_snapshot!.lastSequence, serverSnapshot.lastSequence);
    _snapshot = _snapshot!.copyWith(
      processedEventIds: mergedIds,
      lastSequence: mergedSequence,
      updatedAt: DateTime.now(),
    );
    await store.saveSnapshot(rideId, _snapshot!);
    return _snapshot!;
  }

  /// Strictly allowed transitions: (current state, action) -> next state.
  ///
  /// States absent from this map (the terminal states) have no outgoing
  /// transitions.
  static const Map<RideState, Map<RideAction, RideState>> _transitions = {
    RideState.requested: {
      RideAction.accept: RideState.accepted,
      RideAction.cancel: RideState.cancelled,
      RideAction.expire: RideState.expired,
    },
    RideState.accepted: {
      RideAction.arrive: RideState.arrived,
      RideAction.cancel: RideState.cancelled,
      RideAction.expire: RideState.expired,
    },
    RideState.arrived: {
      RideAction.startTrip: RideState.ongoing,
      RideAction.cancel: RideState.cancelled,
      RideAction.expire: RideState.expired,
    },
    RideState.ongoing: {
      RideAction.completeTrip: RideState.completed,
      RideAction.cancel: RideState.cancelled,
    },
  };

  static RideState? _nextState(RideState state, RideAction action) {
    final allowed = _transitions[state];
    return allowed == null ? null : allowed[action];
  }
}
