import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/data/notifications/push_notification_adapter.dart';
import 'package:safarride/data/safety/sos_share_client.dart';

// ============================================================================
// Track C launch readiness tests.
//
// Contract tests for the push notification adapter and the SOS/share client.
// No real push credentials, signing keys, or phone numbers are used: every
// transport, store, signer, and presentation contract is a fake injected
// through the module constructors.
// ============================================================================

PushPayload dispatchOfferPayload({
  String eventId = 'evt_offer_karachi_1',
  String rideId = 'ride_karachi_1',
  String offerId = 'offer_karachi_1',
}) =>
    PushPayload(
      eventId: eventId,
      type: PushEventType.dispatchOffer,
      title: 'New ride offer',
      body: 'Gulshan → Clifton • PKR 450',
      source: PushSource.fcm,
      rideId: rideId,
      offerId: offerId,
    );

PushPayload stateChangePayload({
  String eventId = 'evt_state_karachi_1',
  String rideId = 'ride_karachi_1',
  String fromState = 'claimed',
  String toState = 'ongoing',
}) =>
    PushPayload(
      eventId: eventId,
      type: PushEventType.rideStateChange,
      title: 'Ride updated',
      body: 'Your ride is now ongoing',
      source: PushSource.apns,
      rideId: rideId,
      fromState: fromState,
      toState: toState,
    );

MaskedPhone maskedKarachiNumber() =>
    MaskedPhone.mask('+923001234567', countryCode: '+92');

/// A relay that fails [failuresBeforeSuccess] times with a transient network
/// error, then succeeds. Used to exercise retry behaviour.
class _CountingRelay implements PhoneRelayClient {
  _CountingRelay({required this.failuresBeforeSuccess});

  int failuresBeforeSuccess;
  int calls = 0;

  @override
  Future<MaskedPhoneRelayResponse> relay(MaskedPhoneRelayRequest request) async {
    calls++;
    if (failuresBeforeSuccess > 0) {
      failuresBeforeSuccess--;
      throw RelayNetworkException(message: 'down');
    }
    return MaskedPhoneRelayResponse(
      relayId: 'relay_$calls',
      status: RelayStatus.delivered,
      maskedTo: request.to,
      deliveredAt: DateTime.now(),
    );
  }
}

void main() {
  group('Push notification adapter contract', () {
    test('parses an FCM dispatch-offer payload into a normalized PushPayload',
        () {
      final parser = DefaultPushPayloadParser();
      final raw = {
        'from': '12345',
        'messageId': 'msg_1',
        'data': {
          'eventId': 'evt_offer_karachi_1',
          'type': 'dispatch_offer',
          'title': 'New ride offer',
          'body': 'Gulshan → Clifton • PKR 450',
          'rideId': 'ride_karachi_1',
          'offerId': 'offer_karachi_1',
        },
      };

      final payload = parser.parse(raw, source: PushSource.fcm);

      expect(payload.eventId, 'evt_offer_karachi_1');
      expect(payload.type, PushEventType.dispatchOffer);
      expect(payload.title, 'New ride offer');
      expect(payload.body, 'Gulshan → Clifton • PKR 450');
      expect(payload.source, PushSource.fcm);
      expect(payload.rideId, 'ride_karachi_1');
      expect(payload.offerId, 'offer_karachi_1');
      expect(payload.data['eventId'], 'evt_offer_karachi_1');
    });

    test('parses FCM notification wrapped in message with sentTime', () {
      final parser = DefaultPushPayloadParser();
      final raw = {
        'message': {
          'notification': {'title': 'Hi', 'body': 'Body'},
          'data': {'eventId': 'evt_wrapped', 'type': 'system'},
          'sentTime': '2026-01-15T12:00:00Z',
        },
      };

      final payload = parser.parse(raw, source: PushSource.fcm);

      expect(payload.eventId, 'evt_wrapped');
      expect(payload.type, PushEventType.system);
      expect(payload.title, 'Hi');
      expect(payload.body, 'Body');
      expect(payload.sentAt, DateTime.parse('2026-01-15T12:00:00Z'));
    });

    test('parses an APNs ride state-change payload', () {
      final parser = DefaultPushPayloadParser();
      final raw = {
        'aps': {
          'alert': {'title': 'Ride updated', 'body': 'Your ride is now ongoing'},
          'type': 'ride_state_change',
        },
        'event-id': 'evt_state_karachi_1',
        'ride-id': 'ride_karachi_1',
        'from-state': 'claimed',
        'to-state': 'ongoing',
      };

      final payload = parser.parse(raw, source: PushSource.apns);

      expect(payload.eventId, 'evt_state_karachi_1');
      expect(payload.type, PushEventType.rideStateChange);
      expect(payload.title, 'Ride updated');
      expect(payload.body, 'Your ride is now ongoing');
      expect(payload.source, PushSource.apns);
      expect(payload.rideId, 'ride_karachi_1');
      expect(payload.fromState, 'claimed');
      expect(payload.toState, 'ongoing');
    });

    test('missing eventId is a non-retryable parse error', () {
      final parser = DefaultPushPayloadParser();
      PushNotificationException? error;
      try {
        parser.parse({'data': {'type': 'dispatch_offer'}},
            source: PushSource.fcm);
        fail('expected PushParseException');
      } on PushParseException catch (caught) {
        error = caught;
      }
      expect(error, isA<PushParseException>());
      expect(error.isRetryable, isFalse);
      expect(isRetryablePushError(error), isFalse);
      expect(isRetryablePushError(Exception('unknown')), isFalse);
    });

    test('duplicate eventId is handled exactly once', () async {
      final parser = FakePushPayloadParser(payload: dispatchOfferPayload());
      final router = FakePushDispatchRouter();
      final store = InMemoryPushEventDedupStore();
      final presentation = FakePushPresentationContract();
      final adapter = PushNotificationAdapter(
        parser: parser,
        router: router,
        dedupStore: store,
        presentation: presentation,
      );
      final raw = <String, dynamic>{};

      final first = await adapter.handleIncoming(
          rawPayload: raw, source: PushSource.fcm, isForeground: true);
      expect(first.action, PushRouteAction.handled);
      expect(first.isDuplicate, isFalse);
      expect(first.presented, isTrue);
      expect(router.offered, hasLength(1));
      expect(presentation.foreground, hasLength(1));

      final second = await adapter.handleIncoming(
          rawPayload: raw, source: PushSource.fcm, isForeground: true);
      expect(second.action, PushRouteAction.duplicated);
      expect(second.isDuplicate, isTrue);
      expect(router.offered, hasLength(1)); // not routed again
      expect(presentation.foreground, hasLength(1)); // not presented again
      expect(store.seenCount, 1);
    });

    test('routes dispatch offers to routeOffer and state changes to routeStateChange',
        () async {
      final parser = FakePushPayloadParser();
      final router = FakePushDispatchRouter();
      final adapter = PushNotificationAdapter(
        parser: parser,
        router: router,
        dedupStore: InMemoryPushEventDedupStore(),
        presentation: FakePushPresentationContract(),
      );

      parser.payload = dispatchOfferPayload(eventId: 'evt_offer_a');
      await adapter.handleIncoming(
          rawPayload: const {}, source: PushSource.fcm, isForeground: false);

      parser.payload = stateChangePayload(eventId: 'evt_state_a');
      await adapter.handleIncoming(
          rawPayload: const {}, source: PushSource.apns, isForeground: false);

      expect(router.offered, hasLength(1));
      expect(router.offered.single.eventId, 'evt_offer_a');
      expect(router.stateChanged, hasLength(1));
      expect(router.stateChanged.single.eventId, 'evt_state_a');
      expect(router.stateChanged.single.fromState, 'claimed');
    });

    test('foreground presents via presentForeground, background via presentBackground',
        () async {
      final parser = FakePushPayloadParser(payload: dispatchOfferPayload());
      final router = FakePushDispatchRouter();
      final presentation = FakePushPresentationContract();
      final adapter = PushNotificationAdapter(
        parser: parser,
        router: router,
        dedupStore: InMemoryPushEventDedupStore(),
        presentation: presentation,
      );

      // Different eventIds so the second push is not treated as a duplicate.
      parser.payload = dispatchOfferPayload(eventId: 'evt_present_fg');
      await adapter.handleIncoming(
          rawPayload: const {}, source: PushSource.fcm, isForeground: true);

      parser.payload = dispatchOfferPayload(eventId: 'evt_present_bg');
      await adapter.handleIncoming(
          rawPayload: const {}, source: PushSource.fcm, isForeground: false);

      expect(presentation.foreground, hasLength(1));
      expect(presentation.background, hasLength(1));
      expect(presentation.foreground.single.eventId, 'evt_present_fg');
      expect(presentation.background.single.eventId, 'evt_present_bg');
    });

    test('presentation failure defers under storeForLater fallback', () async {
      final parser = FakePushPayloadParser(payload: dispatchOfferPayload());
      final router = FakePushDispatchRouter();
      final presentation = FakePushPresentationContract(
          error: PushDeliveryException(message: 'push service down'));
      final adapter = PushNotificationAdapter(
        parser: parser,
        router: router,
        dedupStore: InMemoryPushEventDedupStore(),
        presentation: presentation,
        fallbackStrategy: PushFallbackStrategy.storeForLater,
      );

      final result = await adapter.handleIncoming(
          rawPayload: const {}, source: PushSource.fcm, isForeground: true);

      expect(result.action, PushRouteAction.handled);
      expect(result.presented, isFalse);
      expect(adapter.deferredPayloads, hasLength(1));
      expect(adapter.deferredPayloads.single.eventId, 'evt_offer_karachi_1');
    });

    test('fallbackStrategy ignore does not defer failed presentations',
        () async {
      final parser = FakePushPayloadParser(payload: dispatchOfferPayload());
      final router = FakePushDispatchRouter();
      final presentation = FakePushPresentationContract(
          error: PushDeliveryException(message: 'down'));
      final adapter = PushNotificationAdapter(
        parser: parser,
        router: router,
        dedupStore: InMemoryPushEventDedupStore(),
        presentation: presentation,
        fallbackStrategy: PushFallbackStrategy.ignore,
      );

      final result = await adapter.handleIncoming(
          rawPayload: const {}, source: PushSource.fcm, isForeground: true);

      expect(result.presented, isFalse);
      expect(adapter.deferredPayloads, isEmpty);
    });

    test('expired dedup entries are forgotten', () async {
      final store = InMemoryPushEventDedupStore();
      await store.markSeen('evt_stale', expiresAt: DateTime(2020, 1, 1));

      expect(await store.isSeen('evt_stale'), isFalse);
      expect(store.seenCount, 0);
    });
  });

  group('SOS / live-trip share client contract', () {
    test('issues a signed share token and resolves it successfully',
        () async {
      DateTime now() => DateTime(2026, 1, 15, 12, 0, 0);
      final signer = FakeShareTokenSigner();
      final store = InMemoryShareTokenStore();
      final relay = FakePhoneRelayClient();
      final audit = InMemoryAuditLogger();
      final client = SosShareClient(
        signer: signer,
        store: store,
        relay: relay,
        audit: audit,
        now: now,
      );

      final issued = await client.issueShareToken(
        rideId: 'ride_karachi_1',
        riderId: 'rider_karachi_1',
        expiresAt: DateTime(2026, 1, 15, 13, 0, 0),
      );

      expect(issued.signature, isNotEmpty);
      expect(issued.isValid(now: now()), isTrue);
      expect(store.count, 1);

      final resolved = await client.resolveShareToken(issued.token);
      expect(resolved, issued);
      expect(audit.last?.action, 'token_resolve');
      expect(audit.last?.outcome, 'success');
      expect(audit.last?.rideId, 'ride_karachi_1');
      expect(relay.callCount, 0); // resolve never calls the relay
    });

    test('rejects an expired share token without calling the relay',
        () async {
      final signer = FakeShareTokenSigner();
      final store = InMemoryShareTokenStore();
      final relay = FakePhoneRelayClient();
      final client = SosShareClient(
        signer: signer,
        store: store,
        relay: relay,
        audit: InMemoryAuditLogger(),
        now: () => DateTime(2026, 1, 15, 12, 0, 0),
      );

      final issued = await client.issueShareToken(
        rideId: 'ride_karachi_1',
        riderId: 'rider_karachi_1',
        expiresAt: DateTime(2026, 1, 15, 13, 0, 0),
      );

      // Move the clock past expiry; resolve must reject without calling relay.
      final expiredClient = SosShareClient(
        signer: signer,
        store: store,
        relay: relay,
        audit: InMemoryAuditLogger(),
        now: () => DateTime(2026, 1, 15, 14, 0, 0),
      );

      SosShareException? error;
      try {
        await expiredClient.resolveShareToken(issued.token);
        fail('expected ShareTokenExpiredException');
      } on ShareTokenExpiredException catch (caught) {
        error = caught;
      }
      expect(error, isA<ShareTokenExpiredException>());
      expect(error.isRetryable, isFalse);
      expect(isRetryableSosError(error), isFalse);
      expect(relay.callCount, 0);
    });

    test('rejects a mis-signed token without calling the relay', () async {
      final store = InMemoryShareTokenStore();
      final relay = FakePhoneRelayClient();
      final client = SosShareClient(
        signer: FakeShareTokenSigner(),
        store: store,
        relay: relay,
        audit: InMemoryAuditLogger(),
      );

      await store.writeShareToken(ShareToken(
        token: 'tok_bad',
        rideId: 'ride_karachi_1',
        riderId: 'rider_karachi_1',
        issuedAt: DateTime(2026, 1, 15, 12, 0, 0),
        expiresAt: DateTime(2026, 1, 16, 12, 0, 0),
        signature: 'bad-signature',
      ));

      SosShareException? error;
      try {
        await client.resolveShareToken('tok_bad');
        fail('expected ShareTokenInvalidException');
      } on ShareTokenInvalidException catch (caught) {
        error = caught;
      }
      expect(error, isA<ShareTokenInvalidException>());
      expect(error.isRetryable, isFalse);
      expect(relay.callCount, 0);
    });

    test('rejects a missing token without calling the relay', () async {
      final client = SosShareClient(
        signer: FakeShareTokenSigner(),
        store: InMemoryShareTokenStore(),
        relay: FakePhoneRelayClient(),
        audit: InMemoryAuditLogger(),
      );

      SosShareException? error;
      try {
        await client.resolveShareToken('tok_unknown');
        fail('expected ShareTokenInvalidException');
      } on ShareTokenInvalidException catch (caught) {
        error = caught;
      }
      expect(error.isRetryable, isFalse);
    });

    test('sends an SOS alert through the masked relay and audits it',
        () async {
      final to = maskedKarachiNumber();
      final relay = FakePhoneRelayClient();
      final audit = InMemoryAuditLogger();
      final client = SosShareClient(
        signer: FakeShareTokenSigner(),
        store: InMemoryShareTokenStore(),
        relay: relay,
        audit: audit,
      );

      final response = await client.sendSosAlert(
        to: to,
        rideId: 'ride_karachi_1',
        actorId: 'rider_karachi_1',
        message: 'SOS: medical emergency',
      );

      expect(response.relayId, isNotEmpty);
      expect(response.isSuccess, isTrue);
      expect(response.maskedTo.display, '+92 30XXXX4567');
      expect(relay.callCount, 1);
      expect(relay.requests.single.actorId, 'rider_karachi_1');
      expect(relay.requests.single.message, 'SOS: medical emergency');
      expect(relay.requests.single.to.display, '+92 30XXXX4567');
      expect(audit.last?.action, 'sos_alert');
      expect(audit.last?.outcome, 'success');
      expect(audit.last?.rideId, 'ride_karachi_1');
    });

    test('shareLiveTrip verifies the token before calling the relay',
        () async {
      final signer = FakeShareTokenSigner();
      final store = InMemoryShareTokenStore();
      final relay = FakePhoneRelayClient();
      final client = SosShareClient(
        signer: signer,
        store: store,
        relay: relay,
        audit: InMemoryAuditLogger(),
        now: () => DateTime(2026, 1, 15, 12, 0, 0),
      );

      final issued = await client.issueShareToken(
        rideId: 'ride_karachi_1',
        riderId: 'rider_karachi_1',
        expiresAt: DateTime(2026, 1, 15, 13, 0, 0),
      );

      final expiredClient = SosShareClient(
        signer: signer,
        store: store,
        relay: relay,
        audit: InMemoryAuditLogger(),
        now: () => DateTime(2026, 1, 15, 14, 0, 0),
      );

      SosShareException? error;
      try {
        await expiredClient.shareLiveTrip(
          to: maskedKarachiNumber(),
          rideId: 'ride_karachi_1',
          actorId: 'rider_karachi_1',
          shareToken: issued.token,
          destinationLabel: 'Clifton',
          etaMinutes: 12,
        );
        fail('expected ShareTokenExpiredException');
      } on ShareTokenExpiredException catch (caught) {
        error = caught;
      }
      expect(error, isA<ShareTokenExpiredException>());
      expect(error.isRetryable, isFalse);
      expect(relay.callCount, 0); // no relay call for an expired token
    });

    test('relay network failures are retryable and propagated', () async {
      final client = SosShareClient(
        signer: FakeShareTokenSigner(),
        store: InMemoryShareTokenStore(),
        relay: FakePhoneRelayClient(
            error: RelayNetworkException(message: 'gateway down')),
        audit: InMemoryAuditLogger(),
      );

      SosShareException? error;
      try {
        await client.sendSosAlert(
          to: maskedKarachiNumber(),
          rideId: 'ride_karachi_1',
          actorId: 'rider_karachi_1',
          message: 'SOS',
        );
        fail('expected RelayNetworkException');
      } on RelayNetworkException catch (caught) {
        error = caught;
      }
      expect(error, isA<RelayNetworkException>());
      expect(error.isRetryable, isTrue);
      expect(isRetryableSosError(error), isTrue);
    });

    test('relay client errors (4xx) are non-retryable', () async {
      final client = SosShareClient(
        signer: FakeShareTokenSigner(),
        store: InMemoryShareTokenStore(),
        relay: FakePhoneRelayClient(
            error: RelayClientException(message: 'bad destination', statusCode: 400)),
        audit: InMemoryAuditLogger(),
      );

      SosShareException? error;
      try {
        await client.sendSosAlert(
          to: maskedKarachiNumber(),
          rideId: 'ride_karachi_1',
          actorId: 'rider_karachi_1',
          message: 'SOS',
        );
        fail('expected RelayClientException');
      } on RelayClientException catch (caught) {
        error = caught;
      }
      expect(error, isA<RelayClientException>());
      expect(error.isRetryable, isFalse);
      expect(isRetryableSosError(error), isFalse);
    });
  });

  group('Masked phone relay payload validation', () {
    test('masks a Pakistani mobile number', () {
      final masked = maskedKarachiNumber();

      expect(masked.countryCode, '+92');
      expect(masked.maskedNumber, '30XXXX4567');
      expect(masked.lastFour, '4567');
      expect(masked.display, '+92 30XXXX4567');
    });

    test('keeps country code and last four digits visible with punctuation',
        () {
      final masked = MaskedPhone.mask('+92 300-1234-5678', countryCode: '+92');

      expect(masked.maskedNumber, '30XXXXX5678');
      expect(masked.lastFour, '5678');
      expect(masked.display, '+92 30XXXXX5678');
    });

    test('rejects a phone number too short to mask', () {
      expect(() => MaskedPhone.mask('+92300', countryCode: '+92'),
          throwsA(isA<ArgumentError>()));
    });

    test('rejects a relay request with an empty rideId or message', () {
      final to = maskedKarachiNumber();

      expect(() => MaskedPhoneRelayRequest(
        to: to,
        rideId: '',
        channel: RelayChannel.sms,
        message: 'hi',
      ), throwsA(isA<ArgumentError>()));

      expect(() => MaskedPhoneRelayRequest(
        to: to,
        rideId: 'ride_1',
        channel: RelayChannel.sms,
        message: '',
      ), throwsA(isA<ArgumentError>()));
    });
  });

  group('SOS / share error mapping', () {
    test('isRetryableSosError distinguishes retryable from non-retryable', () {
      expect(isRetryableSosError(RelayNetworkException(message: 'down')), isTrue);
      expect(isRetryableSosError(
              RelayServerException(message: 'overloaded', statusCode: 503)),
          isTrue);
      expect(isRetryableSosError(
              RelayServerException(message: 'rate limited', statusCode: 429)),
          isTrue);
      expect(isRetryableSosError(ShareTokenExpiredException(message: 'expired')),
          isFalse);
      expect(isRetryableSosError(ShareTokenInvalidException(message: 'bad sig')),
          isFalse);
      expect(isRetryableSosError(
              RelayClientException(message: 'bad request', statusCode: 400)),
          isFalse);
      expect(isRetryableSosError(
              RelayClientException(message: 'unauthorized', statusCode: 401)),
          isFalse);
      expect(isRetryableSosError(
              RelayClientException(message: 'not found', statusCode: 404)),
          isFalse);
      expect(isRetryableSosError(Exception('unknown')), isFalse);
    });

    test('retry policy retries only retryable errors', () async {
      // Retryable: two transient failures then success → three attempts total.
      var attempts = 0;
      SosShareException? lastError;
      final relay = _CountingRelay(failuresBeforeSuccess: 2);
      for (var i = 0; i < 3; i++) {
        attempts++;
        lastError = null;
        try {
          await SosShareClient(
            signer: FakeShareTokenSigner(),
            store: InMemoryShareTokenStore(),
            relay: relay,
            audit: InMemoryAuditLogger(),
          ).sendSosAlert(
            to: maskedKarachiNumber(),
            rideId: 'ride_karachi_1',
            actorId: 'rider_karachi_1',
            message: 'SOS',
          );
          break;
        } on SosShareException catch (caught) {
          lastError = caught;
          if (!isRetryableSosError(caught)) {
            rethrow;
          }
        }
      }
      expect(attempts, 3);
      expect(lastError, isNull);

      // Non-retryable: rethrown immediately, exactly one attempt.
      attempts = 0;
      expect(
        () async {
          attempts++;
          await SosShareClient(
            signer: FakeShareTokenSigner(),
            store: InMemoryShareTokenStore(),
            relay: FakePhoneRelayClient(
              error: ShareTokenInvalidException(message: 'bad sig'),
            ),
            audit: InMemoryAuditLogger(),
          ).sendSosAlert(
            to: maskedKarachiNumber(),
            rideId: 'ride_karachi_1',
            actorId: 'rider_karachi_1',
            message: 'SOS',
          );
        },
        throwsA(isA<ShareTokenInvalidException>()),
      );
      expect(attempts, 1);
    });
  });
}
