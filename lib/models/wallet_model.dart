class Wallet {
  final String id;
  final String userId;
  final double balance;
  final List<WalletTransaction> transactions;
  final DateTime lastUpdated;

  Wallet({
    required this.id,
    required this.userId,
    this.balance = 0.0,
    this.transactions = const [],
    required this.lastUpdated,
  });

  factory Wallet.fromJson(Map<String, dynamic> json) {
    return Wallet(
      id: json['id'] ?? '',
      userId: json['userId'] ?? '',
      balance: (json['balance'] ?? 0).toDouble(),
      transactions: (json['transactions'] as List?)
              ?.map((e) => WalletTransaction.fromJson(e))
              .toList() ??
          [],
      lastUpdated:
          DateTime.tryParse(json['lastUpdated'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'balance': balance,
      'transactions': transactions.map((e) => e.toJson()).toList(),
      'lastUpdated': lastUpdated.toIso8601String(),
    };
  }

  Wallet copyWith({
    String? id,
    String? userId,
    double? balance,
    List<WalletTransaction>? transactions,
    DateTime? lastUpdated,
  }) {
    return Wallet(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      balance: balance ?? this.balance,
      transactions: transactions ?? this.transactions,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Wallet &&
        other.id == id &&
        other.userId == userId &&
        other.balance == balance &&
        _listEquals(other.transactions, transactions) &&
        other.lastUpdated == lastUpdated;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        userId.hashCode ^
        balance.hashCode ^
        transactions.hashCode ^
        lastUpdated.hashCode;
  }

  bool _listEquals(List<WalletTransaction> a, List<WalletTransaction> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class WalletTransaction {
  final String id;
  final double amount;
  final TransactionType type;
  final PaymentMethod method;
  final DateTime date;
  final String description;

  WalletTransaction({
    required this.id,
    required this.amount,
    required this.type,
    required this.method,
    required this.date,
    this.description = '',
  });

  factory WalletTransaction.fromJson(Map<String, dynamic> json) {
    return WalletTransaction(
      id: json['id'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      type: TransactionType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => TransactionType.add,
      ),
      method: PaymentMethod.values.firstWhere(
        (e) => e.name == json['method'],
        orElse: () => PaymentMethod.cash,
      ),
      date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      description: json['description'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'amount': amount,
      'type': type.name,
      'method': method.name,
      'date': date.toIso8601String(),
      'description': description,
    };
  }

  WalletTransaction copyWith({
    String? id,
    double? amount,
    TransactionType? type,
    PaymentMethod? method,
    DateTime? date,
    String? description,
  }) {
    return WalletTransaction(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      method: method ?? this.method,
      date: date ?? this.date,
      description: description ?? this.description,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WalletTransaction &&
        other.id == id &&
        other.amount == amount &&
        other.type == type &&
        other.method == method &&
        other.date == date &&
        other.description == description;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        amount.hashCode ^
        type.hashCode ^
        method.hashCode ^
        date.hashCode ^
        description.hashCode;
  }
}

enum TransactionType {
  add,
  deduct,
}

enum PaymentMethod {
  cash,
  jazzcash,
  easypaisa,
  card,
}
