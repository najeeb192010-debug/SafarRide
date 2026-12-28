# Phase 4: Ledger Service

## Files created

- `lib/payments/ledger_service.dart` — double-entry, append-only ledger service.
- `test/ledger_service_test.dart` — unit tests with `InMemoryLedgerStore` and `FakeServerFinalizationHook`.
- `docs/phase4-ledger-service.md` — this session note.

Package name (from `pubspec.yaml`) is `safarride`, so the module is imported as
`package:safarride/payments/ledger_service.dart`. It builds on the conventions
established in phases 1–3 (immutable models, `copyWith`, `toJson`/`fromJson`,
`operator ==`/`hashCode`, injectable `Clock`, pluggable contracts).

## Architecture

### Money & currency safety

All amounts are represented in minor units (`int amountMinor`, e.g. PKR paisa)
paired with a currency code (`'PKR'`). A `Money` value object wraps
`amountMinor` + `currency` and exposes a `major` display accessor. Arithmetic
throughout the ledger uses `int` minor units only — no floating point — to
avoid rounding bugs.

### Domain models (immutable: `copyWith`, `toJson`/`fromJson`, `==`/`hashCode`)

- `AccountRef` — `accountId`, `ownerId`, `accountType`
  (`riderWallet`, `driverWallet`, `cashClearing`, `khataAccount`,
  `platformCommission`, `feeClearing`, `promoClearing`).
- `EntrySide` enum — `debit`, `credit`.
- `LedgerEntryType` enum — `rideFare`, `platformCommission`, `driverPayout`,
  `cancellationFee`, `cashCollection`, `khataAdjustment`, `walletTopup`,
  `refund`, `reversal`, `disputeHold`.
- `PostingStatus` enum — `pending`, `finalized`, `reversed`, `rejected`.
- `LedgerLine` — `lineId`, `account`, `side`, `amountMinor`, `currency`, `memo`.
- `JournalEntry` — `entryId`, nullable `rideId`, `idempotencyKey`, `entryType`,
  `lines`, `createdAt`, nullable `serverFinalizedAt`/`serverReceiptId`,
  nullable `reversesEntryId`, `metadata`, `status`.
  - `isBalanced` — at least 2 lines, single currency, `sum(debits) == sum(credits) > 0`.
  - `totalDebitsMinor` / `totalCreditsMinor`.
- `LedgerPostingOutcome` enum — `posted`, `duplicateIgnored`,
  `unbalancedJournal`, `invalidAmount`, `currencyMismatch`, `alreadyReversed`,
  `notFound`, `finalizationFailed`.
- `LedgerPostingResult` — `outcome`, nullable `entry`, nullable
  `balanceSnapshot`, `reason`; `isSuccess` getter.
- `RideBalanceSummary` — `rideId`, `currency`, `totalDebitsMinor`,
  `totalCreditsMinor`, `isBalanced`, `netDriverMinor`, `netRiderMinor`,
  `netPlatformMinor`.

### Append-only & double-entry invariants

- Every `JournalEntry` must have ≥2 balanced lines of a single currency where
  `sum(debits) == sum(credits)`; unbalanced journals are rejected with
  `unbalancedJournal`.
- Every line amount must be > 0; otherwise `invalidAmount`.
- All lines must share one currency; otherwise `currencyMismatch`.
- Existing entries are strictly immutable — amounts/lines are never mutated in
  place. Status transitions (pending → finalized) are recorded by appending a
  versioned entry (the store replaces by `entryId`).
- Idempotency via `idempotencyKey`: retrying the same posting returns
  `duplicateIgnored` with the existing entry and zero double-charging.
- Refunds/reversals append compensating entries referencing `reversesEntryId`;
  a second reversal returns `alreadyReversed`.

### Pluggable interfaces (contract-first, no hardcoded network calls)

- `LedgerStore` — append-only persistence:
  `appendEntry`, `findByIdempotencyKey`, `findEntryById`,
  `listEntriesForRide`, `listEntriesForAccount`, `loadAllEntries`.
- `ServerFinalizationHook` — `finalizeEntry(JournalEntry entry)` returning a
  server receipt id; supports pending → finalized reconciliation and retry-safe
  handling of transient failures.
- `Clock` — injectable `DateTime Function() now` (`Clock.system()` /
  `Clock.fixed(...)`) for deterministic timestamps.

### Ride & account reconciliation

- `summarizeRide(rideId, currency)` — verifies debit/credit equality across
  all entries for that ride (including reversals/refunds) and computes per-side
  net amounts (driver/rider/platform).
- `reconcilePendingFinalizations(rideId)` — replays unfinalized entries
  through `ServerFinalizationHook`; entries already finalized are skipped;
  transient failures keep the entry `pending` and are retried on the next call
  without duplicating ledger rows.

### Balance sign convention

Debit = money out of the account (negative balance change), credit = money into
the account (positive). This matches ride-hailing intuition: a rider debited
for a fare sees their wallet decrease; a driver credited for a payout sees it
increase.

## Trade-offs

- **Immutability vs. status transitions:** Amounts/lines are immutable, but the
  posting `status`/`serverReceiptId`/`serverFinalizedAt` must transition during
  reconciliation. This is resolved by appending a versioned entry (the store
  replaces by `entryId`) rather than mutating the original object; the
  `JournalEntry` instances themselves remain immutable.
- **Idempotency key scope:** The idempotency key deduplicates *postings*.
  Reconciliation finalization is a separate lifecycle step keyed on `entryId`,
  so a finalized entry is not re-posted on retry.
- **Single currency per entry:** Journals are scoped to one currency; multi-currency
  settlements require multiple entries. This keeps `isBalanced` simple and
  avoids FX rounding in the ledger.
- **Balance sign convention:** The debit-negative/credit-positive convention is
  application-specific; a strict GAAP mapping would depend on account type
  (asset vs. liability). Documented clearly so consumers interpret signs correctly.

## Edge cases covered

- Balanced ride settlement (fare + platform commission + driver payout +
  cash clearing): `sum(debits) == sum(credits)`, `isBalanced == true`.
- Unbalanced journal rejection → `unbalancedJournal`; no row written.
- Negative/zero amount rejection → `invalidAmount`.
- Currency mismatch across lines → `currencyMismatch`.
- Retry idempotency: duplicate `idempotencyKey` → `duplicateIgnored`, original
  entry returned, `entryCount` unchanged (no double-charge).
- Append-only refund/reversal: original entry remains untouched (`pending`,
  `reversesEntryId` null); compensating entry balances the ride; second
  reversal → `alreadyReversed`.
- `recordRefund` duplicate idempotency key → `duplicateIgnored`.
- Cash/Khata/wallet adjustments and cancellation fee posting reflected in
  per-account balances with correct signs.
- Server finalization: transient failure keeps entry `pending`;
  `reconcilePendingFinalizations` finalizes cleanly on retry without
  duplicating rows; a third reconciliation is a no-op.
- `JournalEntry`/`LedgerLine` value equality and `hashCode` (element-wise for
  lists, since Dart `List.==`/`hashCode` are reference-based).

## Verification

```
flutter analyze lib/payments/ledger_service.dart test/ledger_service_test.dart
No issues found!
```

```
flutter test test/ledger_service_test.dart
+10: All tests passed!
```

Full suite:

```
flutter test
+76: All tests passed!
```

(26 pre-existing + 16 Phase 1 state machine + 14 Phase 2 matching service +
10 Phase 3 location streamer + 10 Phase 4 ledger service.)

## Guardrails respected

- `android/build/` was not touched.
- `android/app/google-services.json` was not created or committed.
- No hardcoded network or database calls; all side effects go through
  `LedgerStore`, `ServerFinalizationHook`, and `Clock`.
