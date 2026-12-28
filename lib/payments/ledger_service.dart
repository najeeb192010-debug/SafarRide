/// Double-entry ledger service for SafarRide payments.
///
/// Records ride settlements, commissions, payouts, cancellations, refunds and
/// wallet adjustments as immutable, append-only [JournalEntry]s. Every entry
/// is double-entry balanced: the sum of debit minor units equals the sum of
/// credit minor units for a single currency. Unbalanced journals are rejected
/// with [LedgerPostingOutcome.unbalancedJournal].
///
/// All amounts are stored in minor units (e.g. PKR paisa as an `int`) to avoid
/// floating-point rounding bugs, paired with a currency code such as `'PKR'`.
///
/// The service is contract-first: persistence and server finalization are
/// delegated to pluggable abstractions so there are no hardcoded network or
/// database calls:
///
///   * [LedgerStore]        — append-only persistence of entries.
///   * [ServerFinalizationHook] — server-authoritative pending → finalized
///     reconciliation with receipt ids.
///   * [Clock]              — injectable time source for deterministic tests.
///
/// Idempotency is keyed on [JournalEntry.idempotencyKey]: retrying the same
/// posting returns [LedgerPostingOutcome.duplicateIgnored] with the existing
/// entry and zero double-charging. Compensating refunds/reversals append new
/// entries that reference `reversesEntryId`, so a second reversal returns
/// [LedgerPostingOutcome.alreadyReversed].
library;

/// Currency-safe amount representation: minor units plus an ISO currency code.
class Money {
  final int amountMinor;
  final String currency;

  const Money({required this.amountMinor, required this.currency});

  /// The major-unit value (e.g. PKR rupees) with decimal places implied by the
  /// currency. This is a display convenience only; arithmetic always uses
  /// [amountMinor].
  double get major => amountMinor / 100.0;

  Money copyWith({int? amountMinor, String? currency}) {
    return Money(
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
    );
  }

  Map<String, dynamic> toJson() {
    return {'amountMinor': amountMinor, 'currency': currency};
  }

  factory Money.fromJson(Map<String, dynamic> json) {
    return Money(
      amountMinor: (json['amountMinor'] ?? 0) as int,
      currency: json['currency'] ?? 'PKR',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Money &&
        other.amountMinor == amountMinor &&
        other.currency == currency;
  }

  @override
  int get hashCode => Object.hash(amountMinor, currency);

  @override
  String toString() => 'Money($amountMinor $currency)';
}

/// A reference to a ledger account.
class AccountRef {
  final String accountId;
  final String ownerId;
  final String accountType; // riderWallet | driverWallet | cashClearing | ...

  const AccountRef({
    required this.accountId,
    required this.ownerId,
    required this.accountType,
  });

  bool get isRiderWallet => accountType == 'riderWallet';
  bool get isDriverWallet => accountType == 'driverWallet';
  bool get isCashClearing => accountType == 'cashClearing';
  bool get isKhataAccount => accountType == 'khataAccount';
  bool get isPlatformCommission => accountType == 'platformCommission';
  bool get isFeeClearing => accountType == 'feeClearing';
  bool get isPromoClearing => accountType == 'promoClearing';

  AccountRef copyWith({String? accountId, String? ownerId, String? accountType}) {
    return AccountRef(
      accountId: accountId ?? this.accountId,
      ownerId: ownerId ?? this.ownerId,
      accountType: accountType ?? this.accountType,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'accountId': accountId,
      'ownerId': ownerId,
      'accountType': accountType,
    };
  }

  factory AccountRef.fromJson(Map<String, dynamic> json) {
    return AccountRef(
      accountId: json['accountId'] ?? '',
      ownerId: json['ownerId'] ?? '',
      accountType: json['accountType'] ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AccountRef &&
        other.accountId == accountId &&
        other.ownerId == ownerId &&
        other.accountType == accountType;
  }

  @override
  int get hashCode => Object.hash(accountId, ownerId, accountType);

  @override
  String toString() => 'AccountRef($accountId, $accountType)';
}

/// Debit or credit side of a posting.
enum EntrySide {
  debit,
  credit,
}

/// The business nature of a journal entry.
enum LedgerEntryType {
  rideFare,
  platformCommission,
  driverPayout,
  cancellationFee,
  cashCollection,
  khataAdjustment,
  walletTopup,
  refund,
  reversal,
  disputeHold,
}

/// Status of a journal entry on the server.
enum PostingStatus {
  pending,
  finalized,
  reversed,
  rejected,
}

/// One side (debit or credit) of a double-entry line.
class LedgerLine {
  final String lineId;
  final AccountRef account;
  final EntrySide side;
  final int amountMinor;
  final String currency;
  final String memo;

  const LedgerLine({
    required this.lineId,
    required this.account,
    required this.side,
    required this.amountMinor,
    required this.currency,
    required this.memo,
  });

  bool get isDebit => side == EntrySide.debit;
  bool get isCredit => side == EntrySide.credit;

  LedgerLine copyWith({
    String? lineId,
    AccountRef? account,
    EntrySide? side,
    int? amountMinor,
    String? currency,
    String? memo,
  }) {
    return LedgerLine(
      lineId: lineId ?? this.lineId,
      account: account ?? this.account,
      side: side ?? this.side,
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
      memo: memo ?? this.memo,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'lineId': lineId,
      'account': account.toJson(),
      'side': side.name,
      'amountMinor': amountMinor,
      'currency': currency,
      'memo': memo,
    };
  }

  factory LedgerLine.fromJson(Map<String, dynamic> json) {
    return LedgerLine(
      lineId: json['lineId'] ?? '',
      account: AccountRef.fromJson(json['account'] ?? {}),
      side: EntrySide.values.firstWhere(
        (e) => e.name == json['side'],
        orElse: () => EntrySide.debit,
      ),
      amountMinor: (json['amountMinor'] ?? 0) as int,
      currency: json['currency'] ?? 'PKR',
      memo: json['memo'] ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LedgerLine &&
        other.lineId == lineId &&
        other.account == account &&
        other.side == side &&
        other.amountMinor == amountMinor &&
        other.currency == currency &&
        other.memo == memo;
  }

  @override
  int get hashCode =>
      Object.hash(lineId, account, side, amountMinor, currency, memo);

  @override
  String toString() => 'LedgerLine($lineId, ${side.name}, $amountMinor $currency)';
}

/// An immutable, append-only double-entry journal entry.
class JournalEntry {
  final String entryId;
  final String? rideId;
  final String idempotencyKey;
  final LedgerEntryType entryType;
  final List<LedgerLine> lines;
  final DateTime createdAt;
  final DateTime? serverFinalizedAt;
  final String? serverReceiptId;
  final String? reversesEntryId;
  final Map<String, dynamic>? metadata;
  final PostingStatus status;

  const JournalEntry({
    required this.entryId,
    this.rideId,
    required this.idempotencyKey,
    required this.entryType,
    required this.lines,
    required this.createdAt,
    this.serverFinalizedAt,
    this.serverReceiptId,
    this.reversesEntryId,
    this.metadata,
    this.status = PostingStatus.pending,
  });

  /// True when every line is debited/credited in a single currency and the
  /// journal is balanced (sum debits == sum credits).
  bool get isBalanced {
    if (lines.isEmpty) return false;
    final currency = lines.first.currency;
    if (lines.any((l) => l.currency != currency)) return false;
    final debits = lines.where((l) => l.isDebit).fold<int>(0, (s, l) => s + l.amountMinor);
    final credits = lines.where((l) => l.isCredit).fold<int>(0, (s, l) => s + l.amountMinor);
    return debits == credits && debits > 0;
  }

  /// Total debit minor units for this entry's currency.
  int get totalDebitsMinor =>
      lines.where((l) => l.isDebit).fold<int>(0, (s, l) => s + l.amountMinor);

  /// Total credit minor units for this entry's currency.
  int get totalCreditsMinor =>
      lines.where((l) => l.isCredit).fold<int>(0, (s, l) => s + l.amountMinor);

  /// Element-wise equality for two line lists (Dart List.== is reference-based).
  static bool _linesEqual(List<LedgerLine> a, List<LedgerLine> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Element-wise hash code for a line list (List.hashCode is reference-based).
  static int _linesHashCode(List<LedgerLine> lines) {
    var hash = 0;
    for (final line in lines) {
      hash = hash * 31 + line.hashCode;
    }
    return hash;
  }

  JournalEntry copyWith({
    String? entryId,
    String? rideId,
    String? idempotencyKey,
    LedgerEntryType? entryType,
    List<LedgerLine>? lines,
    DateTime? createdAt,
    DateTime? serverFinalizedAt,
    String? serverReceiptId,
    String? reversesEntryId,
    Map<String, dynamic>? metadata,
    PostingStatus? status,
  }) {
    return JournalEntry(
      entryId: entryId ?? this.entryId,
      rideId: rideId ?? this.rideId,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      entryType: entryType ?? this.entryType,
      lines: lines ?? this.lines,
      createdAt: createdAt ?? this.createdAt,
      serverFinalizedAt: serverFinalizedAt ?? this.serverFinalizedAt,
      serverReceiptId: serverReceiptId ?? this.serverReceiptId,
      reversesEntryId: reversesEntryId ?? this.reversesEntryId,
      metadata: metadata ?? this.metadata,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'entryId': entryId,
      'rideId': rideId,
      'idempotencyKey': idempotencyKey,
      'entryType': entryType.name,
      'lines': lines.map((l) => l.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'serverFinalizedAt': serverFinalizedAt?.toIso8601String(),
      'serverReceiptId': serverReceiptId,
      'reversesEntryId': reversesEntryId,
      'metadata': metadata,
      'status': status.name,
    };
  }

  factory JournalEntry.fromJson(Map<String, dynamic> json) {
    return JournalEntry(
      entryId: json['entryId'] ?? '',
      rideId: json['rideId'],
      idempotencyKey: json['idempotencyKey'] ?? '',
      entryType: LedgerEntryType.values.firstWhere(
        (e) => e.name == json['entryType'],
        orElse: () => LedgerEntryType.rideFare,
      ),
      lines: (json['lines'] as List? ?? const [])
          .map((e) => LedgerLine.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      serverFinalizedAt: DateTime.tryParse(json['serverFinalizedAt'] ?? ''),
      serverReceiptId: json['serverReceiptId'],
      reversesEntryId: json['reversesEntryId'],
      metadata: json['metadata'],
      status: PostingStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => PostingStatus.pending,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is JournalEntry &&
        other.entryId == entryId &&
        other.rideId == rideId &&
        other.idempotencyKey == idempotencyKey &&
        other.entryType == entryType &&
        _linesEqual(other.lines, lines) &&
        other.createdAt == createdAt &&
        other.serverFinalizedAt == serverFinalizedAt &&
        other.serverReceiptId == serverReceiptId &&
        other.reversesEntryId == reversesEntryId &&
        other.metadata == metadata &&
        other.status == status;
  }

  @override
  int get hashCode => Object.hash(
      entryId,
      rideId,
      idempotencyKey,
      entryType,
      _linesHashCode(lines),
      createdAt,
      serverFinalizedAt,
      serverReceiptId,
      reversesEntryId,
      metadata,
      status);

  @override
  String toString() => 'JournalEntry($entryId, $idempotencyKey, $status)';
}

/// Outcome of attempting to post a journal entry.
enum LedgerPostingOutcome {
  posted,
  duplicateIgnored,
  unbalancedJournal,
  invalidAmount,
  currencyMismatch,
  alreadyReversed,
  notFound,
  finalizationFailed,
}

/// Result of posting or compensating a ledger entry.
class LedgerPostingResult {
  final LedgerPostingOutcome outcome;
  final JournalEntry? entry;
  /// Snapshot of per-account balances after applying the entry (minor units).
  final Map<String, int>? balanceSnapshot;
  final String? reason;

  const LedgerPostingResult({
    required this.outcome,
    this.entry,
    this.balanceSnapshot,
    this.reason,
  });

  bool get isSuccess => outcome == LedgerPostingOutcome.posted;

  LedgerPostingResult copyWith({
    LedgerPostingOutcome? outcome,
    JournalEntry? entry,
    Map<String, int>? balanceSnapshot,
    String? reason,
  }) {
    return LedgerPostingResult(
      outcome: outcome ?? this.outcome,
      entry: entry ?? this.entry,
      balanceSnapshot: balanceSnapshot ?? this.balanceSnapshot,
      reason: reason ?? this.reason,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LedgerPostingResult &&
        other.outcome == outcome &&
        other.entry == entry &&
        mapEquals(other.balanceSnapshot, balanceSnapshot) &&
        other.reason == reason;
  }

  @override
  int get hashCode => Object.hash(outcome, entry, balanceSnapshot, reason);

  @override
  String toString() =>
      'LedgerPostingResult($outcome, entry=${entry?.entryId}, reason=$reason)';

  static bool mapEquals(Map<String, int>? a, Map<String, int>? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    return a.entries.every((e) => b[e.key] == e.value);
  }
}

/// Per-ride balance summary after applying all entries (incl. reversals).
class RideBalanceSummary {
  final String rideId;
  final String currency;
  final int totalDebitsMinor;
  final int totalCreditsMinor;
  final bool isBalanced;
  final int netDriverMinor;
  final int netRiderMinor;
  final int netPlatformMinor;

  const RideBalanceSummary({
    required this.rideId,
    required this.currency,
    required this.totalDebitsMinor,
    required this.totalCreditsMinor,
    required this.isBalanced,
    required this.netDriverMinor,
    required this.netRiderMinor,
    required this.netPlatformMinor,
  });

  RideBalanceSummary copyWith({
    String? rideId,
    String? currency,
    int? totalDebitsMinor,
    int? totalCreditsMinor,
    bool? isBalanced,
    int? netDriverMinor,
    int? netRiderMinor,
    int? netPlatformMinor,
  }) {
    return RideBalanceSummary(
      rideId: rideId ?? this.rideId,
      currency: currency ?? this.currency,
      totalDebitsMinor: totalDebitsMinor ?? this.totalDebitsMinor,
      totalCreditsMinor: totalCreditsMinor ?? this.totalCreditsMinor,
      isBalanced: isBalanced ?? this.isBalanced,
      netDriverMinor: netDriverMinor ?? this.netDriverMinor,
      netRiderMinor: netRiderMinor ?? this.netRiderMinor,
      netPlatformMinor: netPlatformMinor ?? this.netPlatformMinor,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RideBalanceSummary &&
        other.rideId == rideId &&
        other.currency == currency &&
        other.totalDebitsMinor == totalDebitsMinor &&
        other.totalCreditsMinor == totalCreditsMinor &&
        other.isBalanced == isBalanced &&
        other.netDriverMinor == netDriverMinor &&
        other.netRiderMinor == netRiderMinor &&
        other.netPlatformMinor == netPlatformMinor;
  }

  @override
  int get hashCode => Object.hash(
      rideId, currency, totalDebitsMinor, totalCreditsMinor, isBalanced,
      netDriverMinor, netRiderMinor, netPlatformMinor);

  @override
  String toString() =>
      'RideBalanceSummary($rideId, $currency, balanced=$isBalanced)';
}

// ============================================================================
// Pluggable contracts
// ============================================================================

/// Append-only ledger persistence. Implementations must never mutate or delete
/// an entry that has already been appended.
abstract class LedgerStore {
  /// Appends [entry] and returns it. Must be idempotent per idempotency key:
  /// if an entry with the same idempotency key already exists, return it
  /// without creating a duplicate row.
  Future<JournalEntry> appendEntry(JournalEntry entry);

  /// Finds an entry previously stored under [idempotencyKey], or null.
  Future<JournalEntry?> findByIdempotencyKey(String idempotencyKey);

  /// Finds an entry by its [entryId], or null.
  Future<JournalEntry?> findEntryById(String entryId);

  /// All entries touching [rideId], in insertion order.
  Future<List<JournalEntry>> listEntriesForRide(String rideId);

  /// All entries touching [accountId], in insertion order.
  Future<List<JournalEntry>> listEntriesForAccount(String accountId);

  /// Every entry in the store (used by reconciliation).
  Future<List<JournalEntry>> loadAllEntries();
}

/// Server-authoritative finalization hook. Moves a pending entry to
/// `finalized` and returns a server receipt id. May throw on transient
/// failure; the entry stays `pending` and is retried by
/// [LedgerService.reconcilePendingFinalizations].
abstract class ServerFinalizationHook {
  /// Finalize [entry] on the server and return the receipt id.
  Future<String> finalizeEntry(JournalEntry entry);
}

/// Injectable clock for deterministic time in tests.
class Clock {
  final DateTime Function() now;

  Clock({required this.now});

  Clock.system() : now = DateTime.now;

  Clock.fixed(DateTime fixed) : this(now: () => fixed);
}

// ============================================================================
// Ledger service
// ============================================================================

/// Appends-only, double-entry ledger service for SafarRide payments.
class LedgerService {
  final LedgerStore store;
  final ServerFinalizationHook finalizationHook;
  final Clock clock;

  LedgerService({
    required this.store,
    required this.finalizationHook,
    required this.clock,
  });

  /// Posts a double-entry [JournalEntry].
  ///
  /// Validates:
  ///   * at least 2 lines, single currency,
  ///   * sum(debits) == sum(credits) > 0  (else `unbalancedJournal`),
  ///   * every amount > 0 (else `invalidAmount`),
  ///   * idempotency: same [idempotencyKey] already posted → `duplicateIgnored`.
  ///
  /// On success the entry is appended as `pending` and returned with
  /// [LedgerPostingOutcome.posted].
  Future<LedgerPostingResult> post(JournalEntry entry) async {
    // Idempotency: same key already processed.
    final existing = await store.findByIdempotencyKey(entry.idempotencyKey);
    if (existing != null) {
      return LedgerPostingResult(
        outcome: LedgerPostingOutcome.duplicateIgnored,
        entry: existing,
        balanceSnapshot: await _balanceSnapshot(),
        reason: 'idempotency key ${entry.idempotencyKey} already posted',
      );
    }

    // Structural validation.
    if (entry.lines.length < 2) {
      return _reject(
        LedgerPostingOutcome.unbalancedJournal,
        'journal must have at least 2 lines',
      );
    }

    final currency = entry.lines.first.currency;
    if (entry.lines.any((l) => l.currency != currency)) {
      return _reject(
        LedgerPostingOutcome.currencyMismatch,
        'all lines must share the same currency',
      );
    }

    for (final line in entry.lines) {
      if (line.amountMinor <= 0) {
        return _reject(
          LedgerPostingOutcome.invalidAmount,
          'line ${line.lineId} has non-positive amount ${line.amountMinor}',
        );
      }
    }

    if (!entry.isBalanced) {
      return _reject(
        LedgerPostingOutcome.unbalancedJournal,
        'sum of debits does not equal sum of credits',
      );
    }

    final posted = entry.copyWith(
      createdAt: clock.now(),
      status: PostingStatus.pending,
    );
    final saved = await store.appendEntry(posted);
    return LedgerPostingResult(
      outcome: LedgerPostingOutcome.posted,
      entry: saved,
      balanceSnapshot: await _balanceSnapshot(),
    );
  }

  /// Records a refund for [originalEntryId] by appending a compensating
  /// [JournalEntry] of type [LedgerEntryType.refund] that references
  /// `reversesEntryId`. A second reversal of the same original entry returns
  /// [LedgerPostingOutcome.alreadyReversed].
  Future<LedgerPostingResult> recordRefund({
    required String originalEntryId,
    required String driverId,
    required int amountMinor,
    required String currency,
    required String idempotencyKey,
    String? memo,
  }) async {
    final original = await store.findEntryById(originalEntryId);
    if (original == null) {
      return _reject(
        LedgerPostingOutcome.notFound,
        'original entry $originalEntryId not found',
      );
    }

    // Idempotency: same refund key already processed.
    final existingRefund = await store.findByIdempotencyKey(idempotencyKey);
    if (existingRefund != null) {
      return LedgerPostingResult(
        outcome: LedgerPostingOutcome.duplicateIgnored,
        entry: existingRefund,
        balanceSnapshot: await _balanceSnapshot(),
        reason: 'idempotency key $idempotencyKey already posted',
      );
    }

    // Prevent duplicate reversals: any existing entry that reverses this one.
    final all = await store.loadAllEntries();
    final alreadyReversed = all.any(
      (e) => e.reversesEntryId == originalEntryId && e.entryId != originalEntryId,
    );
    if (alreadyReversed) {
      final compensating = all.firstWhere(
        (e) => e.reversesEntryId == originalEntryId && e.entryId != originalEntryId,
      );
      return LedgerPostingResult(
        outcome: LedgerPostingOutcome.alreadyReversed,
        entry: compensating,
        balanceSnapshot: await _balanceSnapshot(),
        reason: 'entry $originalEntryId already reversed by ${compensating.entryId}',
      );
    }

    // Find the rider/driver accounts from the original lines to mirror them.
    final debitAccounts = original.lines.where((l) => l.isDebit).toList();
    final creditAccounts = original.lines.where((l) => l.isCredit).toList();

    final lines = <LedgerLine>[];
    // Compensating entry: flip the original sides for the refund amount.
    for (final credit in creditAccounts) {
      lines.add(LedgerLine(
        lineId: 'REFUND_LINE_${credit.lineId}',
        account: credit.account,
        side: EntrySide.debit,
        amountMinor: amountMinor,
        currency: currency,
        memo: memo ?? 'Refund of ${credit.account.accountId} credit',
      ));
    }
    for (final debit in debitAccounts) {
      lines.add(LedgerLine(
        lineId: 'REFUND_LINE_${debit.lineId}',
        account: debit.account,
        side: EntrySide.credit,
        amountMinor: amountMinor,
        currency: currency,
        memo: memo ?? 'Refund of ${debit.account.accountId} debit',
      ));
    }

    if (lines.length < 2) {
      return _reject(
        LedgerPostingOutcome.unbalancedJournal,
        'cannot build compensating refund lines',
      );
    }

    final refundEntry = JournalEntry(
      entryId: 'REFUND_$originalEntryId',
      rideId: original.rideId,
      idempotencyKey: idempotencyKey,
      entryType: LedgerEntryType.refund,
      lines: lines,
      createdAt: clock.now(),
      reversesEntryId: originalEntryId,
      metadata: {'originalEntryId': originalEntryId, 'driverId': driverId},
    );
    return post(refundEntry);
  }

  /// Reverses [entryId] by appending a compensating [JournalEntry] of type
  /// [LedgerEntryType.reversal] referencing `reversesEntryId`. Returns
  /// [LedgerPostingOutcome.alreadyReversed] if a reversal already exists.
  Future<LedgerPostingResult> reverseEntry({
    required String entryId,
    required String idempotencyKey,
    String? memo,
  }) async {
    final original = await store.findEntryById(entryId);
    if (original == null) {
      return _reject(
        LedgerPostingOutcome.notFound,
        'entry $entryId not found',
      );
    }

    // Idempotency: same reversal key already processed.
    final existingReversalByKey =
        await store.findByIdempotencyKey(idempotencyKey);
    if (existingReversalByKey != null) {
      return LedgerPostingResult(
        outcome: LedgerPostingOutcome.duplicateIgnored,
        entry: existingReversalByKey,
        balanceSnapshot: await _balanceSnapshot(),
        reason: 'idempotency key $idempotencyKey already posted',
      );
    }

    final all = await store.loadAllEntries();
    JournalEntry? existingReversal;
    for (final e in all) {
      if (e.reversesEntryId == entryId && e.entryId != entryId) {
        existingReversal = e;
        break;
      }
    }
    if (existingReversal != null) {
      return LedgerPostingResult(
        outcome: LedgerPostingOutcome.alreadyReversed,
        entry: existingReversal,
        balanceSnapshot: await _balanceSnapshot(),
        reason: 'entry $entryId already reversed by ${existingReversal.entryId}',
      );
    }

    // Build compensating lines: flip each side of the original.
    final lines = <LedgerLine>[];
    for (final line in original.lines) {
      lines.add(LedgerLine(
        lineId: 'REV_LINE_${line.lineId}',
        account: line.account,
        side: line.isDebit ? EntrySide.credit : EntrySide.debit,
        amountMinor: line.amountMinor,
        currency: line.currency,
        memo: memo ?? 'Reversal of ${line.lineId}',
      ));
    }

    final reversalEntry = JournalEntry(
      entryId: 'REVERSAL_$entryId',
      rideId: original.rideId,
      idempotencyKey: idempotencyKey,
      entryType: LedgerEntryType.reversal,
      lines: lines,
      createdAt: clock.now(),
      reversesEntryId: entryId,
      metadata: {'originalEntryId': entryId},
    );
    return post(reversalEntry);
  }

  /// Summarizes debits/credits for [rideId] across all entries (including
  /// reversals/refunds), verifying balance in [currency].
  Future<RideBalanceSummary> summarizeRide(String rideId, String currency) async {
    final entries = await store.listEntriesForRide(rideId);
    var totalDebits = 0;
    var totalCredits = 0;
    var netDriver = 0;
    var netRider = 0;
    var netPlatform = 0;

    for (final entry in entries) {
      // Use the entry's common currency (from its lines) if set.
      final entryCurrency = entry.lines.isNotEmpty ? entry.lines.first.currency : currency;
      if (entryCurrency != currency) continue;

      totalDebits += entry.totalDebitsMinor;
      totalCredits += entry.totalCreditsMinor;

      for (final line in entry.lines) {
        final acct = line.account.accountType;
        // Debit = money out of the account, credit = money into the account.
        final signed = line.isDebit ? -line.amountMinor : line.amountMinor;
        if (acct == 'driverWallet') netDriver += signed;
        if (acct == 'riderWallet') netRider += signed;
        if (acct == 'platformCommission') netPlatform += signed;
      }
    }

    return RideBalanceSummary(
      rideId: rideId,
      currency: currency,
      totalDebitsMinor: totalDebits,
      totalCreditsMinor: totalCredits,
      isBalanced: totalDebits == totalCredits,
      netDriverMinor: netDriver,
      netRiderMinor: netRider,
      netPlatformMinor: netPlatform,
    );
  }

  /// Replays all `pending` entries for [rideId] through the
  /// [ServerFinalizationHook]. Entries already finalized are skipped; transient
  /// failures keep the entry `pending` and are retried on the next call.
  Future<List<JournalEntry>> reconcilePendingFinalizations(String rideId) async {
    final entries = await store.listEntriesForRide(rideId);
    final finalized = <JournalEntry>[];

    for (final entry in entries) {
      if (entry.status != PostingStatus.pending) continue;
      try {
        final receipt = await finalizationHook.finalizeEntry(entry);
        final updated = entry.copyWith(
          serverFinalizedAt: clock.now(),
          serverReceiptId: receipt,
          status: PostingStatus.finalized,
        );
        await store.appendEntry(updated);
        finalized.add(updated);
      } catch (_) {
        // Transient failure: entry remains pending for the next reconciliation.
      }
    }

    return finalized;
  }

  /// Current balance (minor units) per account id, computed from all entries.
  Future<Map<String, int>> accountBalances() async {
    final balances = <String, int>{};
    final entries = await store.loadAllEntries();
    for (final entry in entries) {
      for (final line in entry.lines) {
        final key = line.account.accountId;
        balances[key] = (balances[key] ?? 0) +
            (line.isDebit ? -line.amountMinor : line.amountMinor);
      }
    }
    return balances;
  }

  LedgerPostingResult _reject(LedgerPostingOutcome outcome, String reason) {
    return LedgerPostingResult(
      outcome: outcome,
      entry: null,
      balanceSnapshot: null,
      reason: reason,
    );
  }

  Future<Map<String, int>> _balanceSnapshot() => accountBalances();
}
