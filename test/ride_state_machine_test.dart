import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/rides/ride_state_machine.dart';

/// In-memory implementation of [RideStateStore] for tests.
///
/// Keeps snapshots in a plain map. All operations complete successfully but
/// asynchronously, mirroring a real persisted store.
class InMemoryRideStateStore implements RideStateStore {
  final Map<String, RideSnapshot> _store = {};

  @override
  Future<RideSnapshot?> loadSnapshot(String rideId) async {
    return _store[rideId];
  }

  @override
  Future<void> saveSnapshot(String rideId, RideSnapshot snapshot) async {
    _store[rideId] = snapshot;
  }
}

/// Fake implementation of [RideEventSender] for tests.
///
/// Records every successfully delivered event and can be configured to fail
/// transiently, which exercises the offline queue and reconnect replay.
class FakeRideEventSender implements RideEventSender {
  final List<RideEvent> sent = [];

  /// Fail the next `count` deliveries with a [TransientSendException].
  int failNext = 0;

  /// Fail the delivery whose index in [sent] equals this value, then clear.
  /// Useful for stopping a flush part-way through.
  int? failOnIndex;

  @override
  Future<void> sendEvent(RideEvent event) async {
    final index = sent.length;
    if (failOnIndex != null && index == failOnIndex) {
      failOnIndex = null;
      throw TransientSendException('simulated transient failure at index $index');
    }
    if (failNext > 0) {
      failNext -= 1;
      throw TransientSendException('simulated transient failure');
    }
    sent.add(event);
  }
}

void main() {
  group('RideStateMachine', () {
    late InMemoryRideStateStore store;
    late FakeRideEventSender sender;
    late RideStateMachine machine;

    const rideId = 'ride_karachi_01';

    setUp(() {
      store = InMemoryRideStateStore();
      sender = FakeRideEventSender();
      machine = RideStateMachine(
        store: store,
        sender: sender,
        rideId: rideId,
      );
    });

    RideEvent event({
      required String eventId,
      required int sequence,
      required RideAction action,
    }) {
      return RideEvent(
        eventId: eventId,
        sequence: sequence,
        action: action,
        occurredAt: DateTime(2026, 1, 1).add(Duration(seconds: sequence)),
      );
    }

    group('initial state', () {
      test('initRide creates a requested ride when nothing is persisted', () async {
        expect(() => machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept)),
            throwsA(isA<StateError>()));

        await machine.initRide();

        expect(machine.state, RideState.requested);
        expect(machine.lastSequence, 0);
        expect(machine.processedEventIds, isEmpty);
        expect(machine.pendingQueue, isEmpty);

        final persisted = await store.loadSnapshot(rideId);
        expect(persisted, isNotNull);
        expect(persisted!.state, RideState.requested);
        expect(persisted.lastSequence, 0);
        expect(persisted.processedEventIds, isEmpty);
      });

      test('initRide restores the persisted snapshot', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));

        // Simulate app kill: a brand-new machine instance reuses the store.
        final recovered = RideStateMachine(
          store: store,
          sender: FakeRideEventSender(),
          rideId: rideId,
        );
        await recovered.initRide();

        expect(recovered.state, RideState.arrived);
        expect(recovered.lastSequence, 2);
        expect(recovered.processedEventIds, containsAll(['e1', 'e2']));
      });
    });

    group('full lifecycle', () {
      test('requested -> accepted -> arrived -> ongoing -> completed', () async {
        await machine.initRide();

        expect(
          await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.accepted);

        expect(
          await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.arrived);

        expect(
          await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.startTrip)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.ongoing);

        expect(
          await machine.apply(event(eventId: 'e4', sequence: 4, action: RideAction.completeTrip)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.completed);

        final snapshot = await store.loadSnapshot(rideId);
        expect(snapshot!.state, RideState.completed);
        expect(snapshot.lastSequence, 4);
        expect(snapshot.processedEventIds, equals({'e1', 'e2', 'e3', 'e4'}));
        expect(
          sender.sent.map((e) => e.eventId),
          equals(['e1', 'e2', 'e3', 'e4']),
        );
      });

      test('cancel is valid before the trip completes', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));
        await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.startTrip));

        expect(
          await machine.apply(event(eventId: 'e4', sequence: 4, action: RideAction.cancel)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.cancelled);
      });

      test('expire moves requested to expired', () async {
        await machine.initRide();

        expect(
          await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.expire)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.expired);
      });
    });

    group('terminal states block changes', () {
      test('no transitions out of completed', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));
        await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.startTrip));
        await machine.apply(event(eventId: 'e4', sequence: 4, action: RideAction.completeTrip));

        for (final action in RideAction.values) {
          final outcome = await machine.apply(
            event(eventId: 'post_${action.name}', sequence: 5, action: action),
          );
          expect(outcome, ApplyOutcome.rejected);
        }

        expect(machine.state, RideState.completed);
        expect(machine.lastSequence, 4);
      });

      test('cancelled and expired are terminal', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.cancel));
        expect(machine.state, RideState.cancelled);

        expect(
          await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.expire)),
          ApplyOutcome.rejected,
        );
        expect(
          await machine.apply(event(eventId: 'e4', sequence: 4, action: RideAction.arrive)),
          ApplyOutcome.rejected,
        );
        expect(machine.lastSequence, 2);

        // Expired ride on a fresh machine.
        final expired = RideStateMachine(
          store: store,
          sender: FakeRideEventSender(),
          rideId: 'ride_expired',
        );
        await expired.initRide();
        await expired.apply(event(eventId: 'x1', sequence: 1, action: RideAction.expire));
        expect(expired.state, RideState.expired);
        expect(
          await expired.apply(event(eventId: 'x2', sequence: 2, action: RideAction.accept)),
          ApplyOutcome.rejected,
        );
      });
    });

    group('idempotency (eventId)', () {
      test('duplicate eventId is ignored even with a newer sequence', () async {
        await machine.initRide();

        expect(
          await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.accepted);
        expect(machine.lastSequence, 1);

        final duplicate = await machine.apply(
          event(eventId: 'e1', sequence: 9, action: RideAction.arrive),
        );
        expect(duplicate, ApplyOutcome.duplicateIgnored);

        // Ride is unchanged and nothing was re-delivered.
        expect(machine.state, RideState.accepted);
        expect(machine.lastSequence, 1);
        expect(sender.sent, hasLength(1));
      });
    });

    group('monotonic sequence', () {
      test('out-of-order sequence is ignored', () async {
        await machine.initRide();

        expect(
          await machine.apply(event(eventId: 'e1', sequence: 5, action: RideAction.accept)),
          ApplyOutcome.applied,
        );
        expect(machine.lastSequence, 5);

        final outOfOrder = await machine.apply(
          event(eventId: 'e2', sequence: 3, action: RideAction.arrive),
        );
        expect(outOfOrder, ApplyOutcome.outOfOrderIgnored);
        expect(machine.state, RideState.accepted);
        expect(machine.lastSequence, 5);

        // A sequence equal to the last applied one is also out of order.
        final equal = await machine.apply(
          event(eventId: 'e3', sequence: 5, action: RideAction.arrive),
        );
        expect(equal, ApplyOutcome.outOfOrderIgnored);

        // The next valid sequence resumes the lifecycle.
        expect(
          await machine.apply(event(eventId: 'e4', sequence: 6, action: RideAction.arrive)),
          ApplyOutcome.applied,
        );
        expect(machine.state, RideState.arrived);
        expect(machine.lastSequence, 6);
      });
    });

    group('invalid transitions', () {
      test('rejects actions not allowed from the current state', () async {
        await machine.initRide();

        expect(
          await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.startTrip)),
          ApplyOutcome.rejected,
        );
        expect(
          await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.completeTrip)),
          ApplyOutcome.rejected,
        );
        expect(
          await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.arrive)),
          ApplyOutcome.rejected,
        );
        expect(machine.state, RideState.requested);
        expect(machine.lastSequence, 0);

        await machine.apply(event(eventId: 'e4', sequence: 4, action: RideAction.accept));
        expect(
          await machine.apply(event(eventId: 'e5', sequence: 5, action: RideAction.startTrip)),
          ApplyOutcome.rejected,
        ); // accepted -> startTrip is invalid (must arrive first)
        expect(
          await machine.apply(event(eventId: 'e6', sequence: 6, action: RideAction.completeTrip)),
          ApplyOutcome.rejected,
        );
        expect(machine.state, RideState.accepted);
        expect(machine.lastSequence, 4);
      });
    });

    group('offline queue and reconnect replay', () {
      test('queues failed deliveries, stops on transient failure, then replays in ascending sequence order', () async {
        await machine.initRide();

        // Fail the first three deliveries so every apply is queued locally.
        sender.failNext = 3;

        expect(
          await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept)),
          ApplyOutcome.queued,
        );
        expect(
          await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive)),
          ApplyOutcome.queued,
        );
        expect(
          await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.startTrip)),
          ApplyOutcome.queued,
        );

        // Local state advanced optimistically despite delivery failures.
        expect(machine.state, RideState.ongoing);
        expect(machine.lastSequence, 3);
        expect(machine.pendingQueue.map((e) => e.sequence), equals([1, 2, 3]));

        // Reconnect attempt while still failing: stops at the first failure
        // and keeps every remaining event.
        sender.failNext = 1;
        final first = await machine.flushQueue();
        expect(first.flushed, isEmpty);
        expect(first.stoppedEarly, isTrue);
        expect(first.remaining.map((e) => e.sequence), equals([1, 2, 3]));
        expect(machine.pendingQueue.map((e) => e.sequence), equals([1, 2, 3]));

        // Back online: replay in ascending sequence order and clear the queue.
        sender.failNext = 0;
        final second = await machine.flushQueue();
        expect(second.flushed.map((e) => e.sequence), equals([1, 2, 3]));
        expect(second.stoppedEarly, isFalse);
        expect(second.remaining, isEmpty);
        expect(machine.pendingQueue, isEmpty);
        expect(sender.sent.map((e) => e.eventId), equals(['e1', 'e2', 'e3']));

        // Replay does not re-apply transitions locally.
        expect(machine.state, RideState.ongoing);
        expect(machine.lastSequence, 3);
      });

      test('partial flush keeps remaining events for the next attempt', () async {
        await machine.initRide();
        sender.failNext = 3;

        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));
        await machine.apply(event(eventId: 'e3', sequence: 3, action: RideAction.startTrip));

        // Fail the second send of the upcoming flush.
        sender.failNext = 0;
        sender.failOnIndex = 1;

        final result = await machine.flushQueue();
        expect(result.flushed.map((e) => e.sequence), equals([1]));
        expect(result.remaining.map((e) => e.sequence), equals([2, 3]));
        expect(result.stoppedEarly, isTrue);
        expect(machine.pendingQueue.map((e) => e.sequence), equals([2, 3]));

        // Retry once connectivity is stable.
        sender.failOnIndex = null;
        final result2 = await machine.flushQueue();
        expect(result2.flushed.map((e) => e.sequence), equals([2, 3]));
        expect(result2.remaining, isEmpty);
        expect(result2.stoppedEarly, isFalse);
        expect(sender.sent.map((e) => e.eventId), equals(['e1', 'e2', 'e3']));
      });

      test('flushQueue with an empty queue succeeds without sending', () async {
        await machine.initRide();

        final result = await machine.flushQueue();
        expect(result.flushed, isEmpty);
        expect(result.remaining, isEmpty);
        expect(result.stoppedEarly, isFalse);
        expect(sender.sent, isEmpty);
      });
    });

    group('app-kill recovery (restart)', () {
      test('a new machine instance restores state and continues from lastSequence', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));

        // Simulate app kill: new machine, same persisted store.
        final next = RideStateMachine(
          store: store,
          sender: FakeRideEventSender(),
          rideId: rideId,
        );
        await next.initRide();

        expect(next.state, RideState.arrived);
        expect(next.lastSequence, 2);
        expect(next.processedEventIds, containsAll(['e1', 'e2']));

        // Replaying an already-processed event id is a duplicate.
        expect(
          await next.apply(event(eventId: 'e1', sequence: 10, action: RideAction.startTrip)),
          ApplyOutcome.duplicateIgnored,
        );

        // A new event with an old sequence is out of order.
        expect(
          await next.apply(event(eventId: 'e3', sequence: 2, action: RideAction.startTrip)),
          ApplyOutcome.outOfOrderIgnored,
        );

        // The next valid sequence continues the lifecycle from where it stopped.
        expect(
          await next.apply(event(eventId: 'e3', sequence: 3, action: RideAction.startTrip)),
          ApplyOutcome.applied,
        );
        expect(next.state, RideState.ongoing);
        expect(next.lastSequence, 3);
      });
    });

    group('reconcileServerSnapshot', () {
      test('merges processedEventIds without regressing lastSequence', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));
        // Local state: arrived, lastSequence: 2, ids: {e1, e2}

        final server = RideSnapshot(
          rideId: rideId,
          state: RideState.completed,
          lastSequence: 5,
          processedEventIds: {'e2', 'e3', 'e4', 'e5'},
          updatedAt: DateTime(2026, 1, 2),
        );

        final reconciled = await machine.reconcileServerSnapshot(server);

        expect(reconciled.processedEventIds, equals({'e1', 'e2', 'e3', 'e4', 'e5'}));
        expect(reconciled.lastSequence, 5);
        expect(machine.lastSequence, 5);
        expect(machine.processedEventIds, equals({'e1', 'e2', 'e3', 'e4', 'e5'}));

        // The merge is persisted.
        final persisted = await store.loadSnapshot(rideId);
        expect(persisted!.processedEventIds, contains('e3'));
        expect(persisted.lastSequence, 5);
      });

      test('an older server snapshot does not regress lastSequence', () async {
        await machine.initRide();
        await machine.apply(event(eventId: 'e1', sequence: 1, action: RideAction.accept));
        await machine.apply(event(eventId: 'e2', sequence: 2, action: RideAction.arrive));
        // Local lastSequence: 2

        final older = RideSnapshot(
          rideId: rideId,
          state: RideState.requested,
          lastSequence: 1,
          processedEventIds: {'e2'},
          updatedAt: DateTime(2026, 1, 1),
        );

        await machine.reconcileServerSnapshot(older);

        expect(machine.lastSequence, 2);
        expect(machine.processedEventIds, equals({'e1', 'e2'}));
      });
    });
  });
}
