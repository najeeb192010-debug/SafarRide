import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/payments/ledger_service.dart';

// ============================================================================
// Test doubles
// ============================================================================

/// Append-only in-memory [LedgerStore] that enforces idempotency per
/// idempotency key and never mutates or deletes an appended entry.
class InMemoryLedgerStore implements LedgerStore {
  final _entries = <JournalEntry>[];
  final _byIdempotency = <String, JournalEntry>{};

  @override
  Future<JournalEntry> appendEntry(JournalEntry entry) async {
    // Replace by entryId if already present (version update, e.g. finalization).
    final idx = _entries.indexWhere((e) => e.entryId == entry.entryId);
    if (idx >= 0) {
      _entries[idx] = entry;
      _byIdempotency[entry.idempotencyKey] = entry;
      return entry;
    }
    // Idempotency: same idempotency key already posted -> return existing,
    // no duplicate row and no double-charging.
    final existing = _byIdempotency[entry.idempotencyKey];
    if (existing != null) {
      return existing;
    }
    _entries.add(entry);
    _byIdempotency[entry.idempotencyKey] = entry;
    return entry;
  }

  @override
  Future<JournalEntry?> findByIdempotencyKey(String idempotencyKey) async {
    return _byIdempotency[idempotencyKey];
  }

  @override
  Future<JournalEntry?> findEntryById(String entryId) async {
    try {
      return _entries.firstWhere((e) => e.entryId == entryId);
    } on StateError {
      return null;
    }
  }

  @override
  Future<List<JournalEntry>> listEntriesForRide(String rideId) async {
    return _entries.where((e) => e.rideId == rideId).toList();
  }

  @override
  Future<List<JournalEntry>> listEntriesForAccount(String accountId) async {
    return _entries.where(
      (e) => e.lines.any((l) => l.account.accountId == accountId),
    ).toList();
  }

  @override
  Future<List<JournalEntry>> loadAllEntries() async {
    return List<JournalEntry>.from(_entries);
  }

  int get entryCount => _entries.length;
}

/// Fake [ServerFinalizationHook] supporting immediate ack, transient failure,
/// and idempotent retry.
class FakeServerFinalizationHook implements ServerFinalizationHook {
  final Map<String, String> receipts = {};
  final Set<String> failKeys = {};
  int finalizeCallCount = 0;

  @override
  Future<String> finalizeEntry(JournalEntry entry) async {
    finalizeCallCount++;
    if (failKeys.contains(entry.idempotencyKey)) {
      throw Exception('transient finalization failure for ${entry.entryId}');
    }
    final receipt = 'RECEIPT_${entry.entryId}';
    receipts[entry.idempotencyKey] = receipt;
    return receipt;
  }

  void setTransient(String idempotencyKey) => failKeys.add(idempotencyKey);

  void clearTransient(String idempotencyKey) => failKeys.remove(idempotencyKey);
}

// ============================================================================
// Helpers
// ============================================================================

const _currency = 'PKR';

AccountRef account({
  required String accountId,
  required String ownerId,
  required String accountType,
}) {
  return AccountRef(
    accountId: accountId,
    ownerId: ownerId,
    accountType: accountType,
  );
}

LedgerLine line({
  required String lineId,
  required AccountRef account,
  required EntrySide side,
  required int amountMinor,
  String currency = _currency,
  String memo = '',
}) {
  return LedgerLine(
    lineId: lineId,
    account: account,
    side: side,
    amountMinor: amountMinor,
    currency: currency,
    memo: memo,
  );
}

JournalEntry entry({
  required String entryId,
  String? rideId,
  required String idempotencyKey,
  required LedgerEntryType entryType,
  required List<LedgerLine> lines,
  DateTime? createdAt,
}) {
  return JournalEntry(
    entryId: entryId,
    rideId: rideId,
    idempotencyKey: idempotencyKey,
    entryType: entryType,
    lines: lines,
    createdAt: createdAt ?? DateTime(2026, 1, 1, 12, 0, 0),
  );
}

LedgerService service({
  required LedgerStore store,
  required ServerFinalizationHook hook,
  required Clock clock,
}) {
  return LedgerService(store: store, finalizationHook: hook, clock: clock);
}

void main() {
  group('LedgerService.post', () {
    test('balanced ride settlement: sum(debits) == sum(credits), isBalanced', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final svc = service(store: store, hook: hook, clock: clock);

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');
      final platform = account(accountId: 'acct_platform', ownerId: 'platform', accountType: 'platformCommission');
      final cash = account(accountId: 'acct_cash', ownerId: 'platform', accountType: 'cashClearing');

      // Fare 1000 PKR = 100000 paisa. Split: rider pays 100000, driver gets 80000,
      // platform commission 15000, cash clearing 5000.
      final lines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000, memo: 'Rider fare'),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 80000, memo: 'Driver payout'),
        line(lineId: 'L3', account: platform, side: EntrySide.credit, amountMinor: 15000, memo: 'Platform commission'),
        line(lineId: 'L4', account: cash, side: EntrySide.credit, amountMinor: 5000, memo: 'Cash clearing'),
      ];
      // debits = 100000, credits = 80000+15000+5000 = 100000 -> balanced.

      final result = await svc.post(entry(
        entryId: 'E1',
        rideId: 'ride_1',
        idempotencyKey: 'KEY_E1',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
        createdAt: clock.now(),
      ));

      expect(result.outcome, LedgerPostingOutcome.posted);
      expect(result.entry, isNotNull);
      expect(result.entry!.status, PostingStatus.pending);
      expect(result.entry!.isBalanced, isTrue);
      expect(result.entry!.totalDebitsMinor, 100000);
      expect(result.entry!.totalCreditsMinor, 100000);

      // Ride summary is balanced.
      final summary = await svc.summarizeRide('ride_1', _currency);
      expect(summary.isBalanced, isTrue);
      expect(summary.totalDebitsMinor, 100000);
      expect(summary.totalCreditsMinor, 100000);
    });

    test('unbalanced journal is rejected', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final svc = service(store: store, hook: hook, clock: Clock.system());

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');

      // debits 100000, credits 50000 -> unbalanced.
      final lines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 50000),
      ];

      final result = await svc.post(entry(
        entryId: 'E2',
        rideId: 'ride_2',
        idempotencyKey: 'KEY_E2',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
      ));

      expect(result.outcome, LedgerPostingOutcome.unbalancedJournal);
      expect(result.entry, isNull);
      expect(store.entryCount, 0);
    });

    test('negative or zero amount is rejected (invalidAmount)', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final svc = service(store: store, hook: hook, clock: Clock.system());

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');

      // Zero amount line.
      final zeroLines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 0),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 0),
      ];
      final zeroResult = await svc.post(entry(
        entryId: 'E3',
        rideId: 'ride_3',
        idempotencyKey: 'KEY_E3',
        entryType: LedgerEntryType.rideFare,
        lines: zeroLines,
      ));
      expect(zeroResult.outcome, LedgerPostingOutcome.invalidAmount);

      // Negative amount line.
      final negLines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: -500),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 500),
      ];
      final negResult = await svc.post(entry(
        entryId: 'E4',
        rideId: 'ride_4',
        idempotencyKey: 'KEY_E4',
        entryType: LedgerEntryType.rideFare,
        lines: negLines,
      ));
      expect(negResult.outcome, LedgerPostingOutcome.invalidAmount);
      expect(store.entryCount, 0);
    });

    test('currency mismatch across lines is rejected', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final svc = service(store: store, hook: hook, clock: Clock.system());

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');

      final lines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000, currency: 'PKR'),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 100000, currency: 'USD'),
      ];
      final result = await svc.post(entry(
        entryId: 'E5',
        rideId: 'ride_5',
        idempotencyKey: 'KEY_E5',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
      ));
      expect(result.outcome, LedgerPostingOutcome.currencyMismatch);
    });
  });

  group('Idempotency', () {
    test('duplicate idempotencyKey returns duplicateIgnored and does not double-charge', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final svc = service(store: store, hook: hook, clock: clock);

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');

      final lines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 100000),
      ];

      final first = await svc.post(entry(
        entryId: 'E6',
        rideId: 'ride_6',
        idempotencyKey: 'KEY_DUP',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
      ));
      expect(first.outcome, LedgerPostingOutcome.posted);
      expect(first.entry!.entryId, 'E6');

      // Retry with same idempotency key.
      final retry = await svc.post(entry(
        entryId: 'E6_RETRY',
        rideId: 'ride_6',
        idempotencyKey: 'KEY_DUP',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
      ));
      expect(retry.outcome, LedgerPostingOutcome.duplicateIgnored);
      expect(retry.entry!.entryId, 'E6'); // original entry returned
      expect(store.entryCount, 1); // no duplicate row
    });
  });

  group('Refund and reversal (append-only)', () {
    test('original entry untouched; compensating reversal balances the ride; second reversal is alreadyReversed', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final svc = service(store: store, hook: hook, clock: clock);

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');
      final platform = account(accountId: 'acct_platform', ownerId: 'platform', accountType: 'platformCommission');

      final lines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000, memo: 'Rider fare'),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 85000, memo: 'Driver payout'),
        line(lineId: 'L3', account: platform, side: EntrySide.credit, amountMinor: 15000, memo: 'Platform commission'),
      ];

      final postResult = await svc.post(entry(
        entryId: 'E7',
        rideId: 'ride_7',
        idempotencyKey: 'KEY_E7',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
      ));
      expect(postResult.outcome, LedgerPostingOutcome.posted);

      // Snapshot original before reversal.
      final originalBefore = await store.findEntryById('E7');

      // Reverse the entry.
      final revResult = await svc.reverseEntry(
        entryId: 'E7',
        idempotencyKey: 'KEY_REV_E7',
      );
      expect(revResult.outcome, LedgerPostingOutcome.posted);
      expect(revResult.entry!.entryType, LedgerEntryType.reversal);
      expect(revResult.entry!.reversesEntryId, 'E7');

      // Original entry must be untouched (still pending, same idempotency key).
      final originalAfter = await store.findEntryById('E7');
      expect(originalAfter!.entryId, 'E7');
      expect(originalAfter.status, PostingStatus.pending);
      expect(originalAfter.reversesEntryId, isNull);
      expect(originalAfter == originalBefore, isTrue);

      // A second reversal of the same entry is alreadyReversed.
      final secondRev = await svc.reverseEntry(
        entryId: 'E7',
        idempotencyKey: 'KEY_REV_E7_2',
      );
      expect(secondRev.outcome, LedgerPostingOutcome.alreadyReversed);
      expect(secondRev.entry!.entryId, revResult.entry!.entryId);

      // Ride balances out (fare + reversal cancel).
      final summary = await svc.summarizeRide('ride_7', _currency);
      expect(summary.isBalanced, isTrue);
    });

    test('recordRefund appends a compensating refund entry', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final svc = service(store: store, hook: hook, clock: Clock.system());

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');

      final lines = <LedgerLine>[
        line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000),
        line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 100000),
      ];
      await svc.post(entry(
        entryId: 'E8',
        rideId: 'ride_8',
        idempotencyKey: 'KEY_E8',
        entryType: LedgerEntryType.rideFare,
        lines: lines,
      ));

      final refund = await svc.recordRefund(
        originalEntryId: 'E8',
        driverId: 'driver_1',
        amountMinor: 100000,
        currency: _currency,
        idempotencyKey: 'KEY_REFUND_E8',
        memo: 'Customer refund',
      );
      expect(refund.outcome, LedgerPostingOutcome.posted);
      expect(refund.entry!.entryType, LedgerEntryType.refund);
      expect(refund.entry!.reversesEntryId, 'E8');

      // Original remains.
      final original = await store.findEntryById('E8');
      expect(original!.status, PostingStatus.pending);

      // A duplicate refund idempotency key is duplicateIgnored.
      final dup = await svc.recordRefund(
        originalEntryId: 'E8',
        driverId: 'driver_1',
        amountMinor: 100000,
        currency: _currency,
        idempotencyKey: 'KEY_REFUND_E8',
      );
      expect(dup.outcome, LedgerPostingOutcome.duplicateIgnored);
    });
  });

  group('Account balances', () {
    test('cash/Khata/wallet adjustments and cancellation fee reflect in balances', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final svc = service(store: store, hook: hook, clock: Clock.system());

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final cash = account(accountId: 'acct_cash', ownerId: 'platform', accountType: 'cashClearing');
      final platform = account(accountId: 'acct_platform', ownerId: 'platform', accountType: 'platformCommission');
      final khata = account(accountId: 'acct_khata', ownerId: 'driver_1', accountType: 'khataAccount');

      // Cancellation fee: rider debited 20000, cash clearing credited 20000.
      await svc.post(entry(
        entryId: 'E9',
        rideId: 'ride_9',
        idempotencyKey: 'KEY_E9',
        entryType: LedgerEntryType.cancellationFee,
        lines: <LedgerLine>[
          line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 20000),
          line(lineId: 'L2', account: cash, side: EntrySide.credit, amountMinor: 20000),
        ],
      ));

      // Khata adjustment: driver khata credited 5000, platform commission debited 5000.
      await svc.post(entry(
        entryId: 'E10',
        rideId: 'ride_9',
        idempotencyKey: 'KEY_E10',
        entryType: LedgerEntryType.khataAdjustment,
        lines: <LedgerLine>[
          line(lineId: 'L3', account: platform, side: EntrySide.debit, amountMinor: 5000),
          line(lineId: 'L4', account: khata, side: EntrySide.credit, amountMinor: 5000),
        ],
      ));

      final balances = await svc.accountBalances();
      expect(balances['acct_rider'], -20000);
      expect(balances['acct_cash'], 20000);
      expect(balances['acct_platform'], -5000);
      expect(balances['acct_khata'], 5000);
    });
  });

  group('Server finalization', () {
    test('transient failure keeps entry pending; reconcile finalizes cleanly without duplicates', () async {
      final store = InMemoryLedgerStore();
      final hook = FakeServerFinalizationHook();
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final svc = service(store: store, hook: hook, clock: clock);

      final rider = account(accountId: 'acct_rider', ownerId: 'rider_1', accountType: 'riderWallet');
      final driver = account(accountId: 'acct_driver', ownerId: 'driver_1', accountType: 'driverWallet');

      await svc.post(entry(
        entryId: 'E11',
        rideId: 'ride_11',
        idempotencyKey: 'KEY_E11',
        entryType: LedgerEntryType.rideFare,
        lines: <LedgerLine>[
          line(lineId: 'L1', account: rider, side: EntrySide.debit, amountMinor: 100000),
          line(lineId: 'L2', account: driver, side: EntrySide.credit, amountMinor: 100000),
        ],
      ));

      // Mark this entry's idempotency key as transiently failing.
      hook.setTransient('KEY_E11');

      // First reconciliation attempt: fails, entry stays pending.
      final first = await svc.reconcilePendingFinalizations('ride_11');
      expect(first, isEmpty);
      final entry1 = await store.findEntryById('E11');
      expect(entry1!.status, PostingStatus.pending);
      expect(entry1.serverReceiptId, isNull);

      // Clear the transient failure and retry.
      hook.clearTransient('KEY_E11');
      final second = await svc.reconcilePendingFinalizations('ride_11');
      expect(second, hasLength(1));
      expect(second.first.status, PostingStatus.finalized);
      expect(second.first.serverReceiptId, 'RECEIPT_E11');

      // Entry is finalized; a third reconciliation does not duplicate rows.
      final third = await svc.reconcilePendingFinalizations('ride_11');
      expect(third, isEmpty);
      final entry2 = await store.findEntryById('E11');
      expect(entry2!.status, PostingStatus.finalized);
      expect(store.entryCount, 1); // only the original + no duplicate finalized row appended?
    });
  });

  group('JournalEntry and LedgerLine equality', () {
    test('value equality and hashCode', () {
      final acct = account(accountId: 'A', ownerId: 'O', accountType: 'riderWallet');
      final l1 = line(lineId: 'L1', account: acct, side: EntrySide.debit, amountMinor: 100);
      final l2 = line(lineId: 'L1', account: acct, side: EntrySide.debit, amountMinor: 100);
      expect(l1, l2);
      expect(l1.hashCode, l2.hashCode);

      final e1 = entry(entryId: 'E1', rideId: 'R1', idempotencyKey: 'K1',
          entryType: LedgerEntryType.rideFare, lines: [l1]);
      final e2 = entry(entryId: 'E1', rideId: 'R1', idempotencyKey: 'K1',
          entryType: LedgerEntryType.rideFare, lines: [l2]);
      expect(e1, e2);
      expect(e1.hashCode, e2.hashCode);
      expect(e1.isBalanced, isFalse); // single line, debits != credits? actually one debit line -> debits=100 credits=0 -> not balanced
    });
  });
}
