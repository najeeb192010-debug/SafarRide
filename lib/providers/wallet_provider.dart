import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WalletProvider extends ChangeNotifier {
  double _balance = 0.0;
  final double _driverBonus = 0.0;
  final double _driverEarnings = 0.0;
  final double _driverBaseFare = 0.0;
  List<Map<String, dynamic>> _transactions = [];
  final Set<String> _processedTransactionIds = {};
  bool _isLoading = false;
  String? _error;
  List<Map<String, dynamic>> _paymentMethods = [];

  static bool _isValidAmount(double amount) {
    return amount.isFinite && amount > 0;
  }

  double get balance => _balance;
  double get driverBonus => _driverBonus;
  double get driverEarnings => _driverEarnings;
  double get driverBaseFare => _driverBaseFare;
  List<Map<String, dynamic>> get transactions => _transactions;
  bool get isLoading => _isLoading;
  String? get error => _error;
  List<Map<String, dynamic>> get paymentMethods => _paymentMethods;

  WalletProvider() {
    _loadWallet();
  }

  Future<void> _loadWallet() async {
    setLoading(true);
    try {
      final prefs = await SharedPreferences.getInstance();
      _balance = prefs.getDouble('wallet_balance') ?? 500.0;

      final transactionsJson = prefs.getString('wallet_transactions');
      if (transactionsJson != null) {
        // In real app, parse JSON
      } else {
        _transactions = [
          {
            'id': 'txn_1',
            'type': 'credit',
            'amount': 500.0,
            'description': 'Initial Balance',
            'date':
                DateTime.now().subtract(Duration(days: 5)).toIso8601String(),
          },
          {
            'id': 'txn_2',
            'type': 'debit',
            'amount': 150.0,
            'description': 'Ride to Clifton',
            'date':
                DateTime.now().subtract(Duration(days: 3)).toIso8601String(),
          },
          {
            'id': 'txn_3',
            'type': 'debit',
            'amount': 300.0,
            'description': 'Ride to Airport',
            'date':
                DateTime.now().subtract(Duration(days: 1)).toIso8601String(),
          },
        ];
      }

      final methodsJson = prefs.getString('payment_methods');
      if (methodsJson != null) {
        // In real app, parse JSON
      } else {
        _paymentMethods = [
          {
            'id': 'pm_1',
            'type': 'card',
            'last4': '4242',
            'brand': 'Visa',
            'expiry': '12/25',
            'isDefault': true,
          },
          {
            'id': 'pm_2',
            'type': 'bank',
            'name': 'HBL',
            'account': '****1234',
            'isDefault': false,
          },
        ];
      }
    } catch (e) {
      setError('Failed to load wallet: $e');
    } finally {
      setLoading(false);
    }
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void setError(String? value) {
    _error = value;
    notifyListeners();
  }

  Future<void> addMoney(double amount,
      {String? paymentMethodId, String? idempotencyKey}) async {
    if (!_isValidAmount(amount)) {
      setError('Invalid amount');
      return;
    }

    if (idempotencyKey != null &&
        _processedTransactionIds.contains(idempotencyKey)) {
      return; // Idempotent: already processed
    }

    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(seconds: 1));

      _balance += amount;
      final transaction = {
        'id': 'txn_${DateTime.now().millisecondsSinceEpoch}',
        'type': 'credit',
        'amount': amount,
        'description': 'Added money to wallet',
        'date': DateTime.now().toIso8601String(),
      };
      _transactions.insert(0, transaction);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('wallet_balance', _balance);

      if (idempotencyKey != null) {
        _processedTransactionIds.add(idempotencyKey);
      }

      notifyListeners();
    } catch (e) {
      setError('Failed to add money: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<bool> deductMoney(double amount,
      {required String description, String? idempotencyKey}) async {
    if (!_isValidAmount(amount)) {
      setError('Invalid amount');
      return false;
    }
    if (_balance < amount) {
      setError('Insufficient balance');
      return false;
    }

    if (idempotencyKey != null &&
        _processedTransactionIds.contains(idempotencyKey)) {
      return true; // Idempotent: already processed
    }

    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(milliseconds: 500));

      _balance -= amount;
      final transaction = {
        'id': 'txn_${DateTime.now().millisecondsSinceEpoch}',
        'type': 'debit',
        'amount': amount,
        'description': description,
        'date': DateTime.now().toIso8601String(),
      };
      _transactions.insert(0, transaction);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('wallet_balance', _balance);

      if (idempotencyKey != null) {
        _processedTransactionIds.add(idempotencyKey);
      }

      notifyListeners();
      return true;
    } catch (e) {
      setError('Payment failed: $e');
      return false;
    } finally {
      setLoading(false);
    }
  }

  Future<void> addPaymentMethod(Map<String, dynamic> method) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 500));

      final newMethod = {
        'id': 'pm_${DateTime.now().millisecondsSinceEpoch}',
        ...method,
        'isDefault': _paymentMethods.isEmpty,
      };
      _paymentMethods.add(newMethod);

      notifyListeners();
    } catch (e) {
      setError('Failed to add payment method: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> removePaymentMethod(String methodId) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 500));

      _paymentMethods.removeWhere((m) => m['id'] == methodId);

      if (_paymentMethods.isNotEmpty &&
          !_paymentMethods.any((m) => m['isDefault'] == true)) {
        _paymentMethods[0]['isDefault'] = true;
      }

      notifyListeners();
    } catch (e) {
      setError('Failed to remove payment method: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> setDefaultPaymentMethod(String methodId) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 300));

      for (var method in _paymentMethods) {
        method['isDefault'] = method['id'] == methodId;
      }

      notifyListeners();
    } catch (e) {
      setError('Failed to set default: $e');
    } finally {
      setLoading(false);
    }
  }

  Map<String, dynamic>? getDefaultPaymentMethod() {
    try {
      return _paymentMethods.firstWhere((m) => m['isDefault'] == true);
    } catch (e) {
      return _paymentMethods.isNotEmpty ? _paymentMethods.first : null;
    }
  }

  // ---- Refund & Ledger ----

  /// Refunds an amount back to the wallet (e.g., after ride cancellation).
  /// Returns true if the refund was successful.
  Future<bool> refundWallet({
    required double amount,
    required String description,
    required String rideId,
    String? idempotencyKey,
  }) async {
    if (!_isValidAmount(amount)) {
      setError('Invalid refund amount');
      return false;
    }

    if (idempotencyKey != null &&
        _processedTransactionIds.contains(idempotencyKey)) {
      return true; // Idempotent: already processed
    }

    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(milliseconds: 500));

      _balance += amount;
      final transaction = {
        'id': 'txn_${DateTime.now().millisecondsSinceEpoch}',
        'type': 'credit',
        'amount': amount,
        'description': description,
        'rideId': rideId,
        'date': DateTime.now().toIso8601String(),
        'paymentMethod': 'wallet',
      };
      _transactions.insert(0, transaction);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('wallet_balance', _balance);

      if (idempotencyKey != null) {
        _processedTransactionIds.add(idempotencyKey);
      }

      notifyListeners();
      return true;
    } catch (e) {
      setError('Refund failed: $e');
      return false;
    } finally {
      setLoading(false);
    }
  }

  /// Adds a ledger entry for tracking refunds, cancellations, and adjustments.
  void addLedgerEntry({
    required String id,
    required String rideId,
    required double amount,
    required String type,
    required String method,
    required String description,
    String? referenceId,
  }) {
    final entry = {
      'id': id,
      'rideId': rideId,
      'amount': amount.clamp(0.0, double.infinity),
      'type': type,
      'method': method,
      'date': DateTime.now().toIso8601String(),
      'description': description,
      if (referenceId != null) 'referenceId': referenceId,
    };
    _transactions.insert(0, entry);
    notifyListeners();
  }
}
