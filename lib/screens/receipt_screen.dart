import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../app_theme.dart';
import '../models/ride_model.dart';
import '../providers/ride_provider.dart';
import '../providers/wallet_provider.dart';

/// Receipt screen showing locked fare components at trip confirmation.
/// Displays base, distance, time/traffic, demand multiplier, promo discount,
/// payment method, and cancellation/refund/ledger status.
class ReceiptScreen extends StatefulWidget {
  final Ride? ride;
  final FareLock? fareLock;

  const ReceiptScreen({super.key, this.ride, this.fareLock});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  @override
  Widget build(BuildContext context) {
    return Consumer2<RideProvider, WalletProvider>(
      builder: (context, rideProvider, walletProvider, _) {
        final ride = widget.ride ?? rideProvider.currentRide;
        final fareLock = widget.fareLock ?? rideProvider.fareLock;
        final reconciledLock = fareLock?.reconcile();

        if (ride == null) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Receipt'),
              centerTitle: true,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            body: const Center(
              child: Text('No ride data available'),
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppTheme.backgroundLight,
          appBar: AppBar(
            title: const Text('Trip Receipt'),
            centerTitle: true,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(ride),
                const SizedBox(height: 20),
                _buildFareBreakdown(reconciledLock ?? fareLock, ride),
                const SizedBox(height: 20),
                _buildPaymentSection(ride, rideProvider),
                const SizedBox(height: 20),
                _buildStatusSection(ride, rideProvider),
                const SizedBox(height: 20),
                _buildLedgerSection(rideProvider),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryGreen,
                      side: const BorderSide(color: AppTheme.primaryGreen),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(Ride ride) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryGreen.withValues(alpha: 0.3),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.receipt_long,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trip Receipt',
                      style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Ride #${ride.id.substring(ride.id.length - 6)}',
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _formatDate(ride.timestamps.requestedAt),
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFareBreakdown(FareLock? lock, Ride ride) {
    final fare = ride.fare;
    final locked = lock != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.attach_money,
                color: AppTheme.primaryGreen,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Fare Breakdown',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (locked) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'LOCKED',
                    style: TextStyle(
                      color: AppTheme.primaryGreen,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          ..._buildFareRows(lock, fare),
          const Divider(height: 20),
          _buildTotalRow(
            'Total',
            lock?.total ?? ride.fare.total,
            locked,
            isTotal: true,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFareRows(FareLock? lock, FareBreakdown fare) {
    final rows = <Widget>[
      _buildDetailRow(
        'Base Fare',
        'Rs. ${(lock?.baseFare ?? fare.baseFare).toStringAsFixed(0)}',
        lock != null ? lock.baseFare : fare.baseFare,
        AppTheme.textPrimary,
      ),
      _buildDetailRow(
        'Distance Fare',
        'Rs. ${(lock?.distanceFare ?? fare.distanceFare).toStringAsFixed(0)}',
        lock != null ? lock.distanceFare : fare.distanceFare,
        AppTheme.textSecondary,
      ),
      _buildDetailRow(
        'Time / Traffic',
        'Rs. ${(lock?.timeFare ?? 0.0).toStringAsFixed(0)}',
        lock != null ? lock.timeFare : 0.0,
        AppTheme.textSecondary,
      ),
    ];

    if (lock != null && lock.demandMultiplier > 1.0) {
      final demandAmount =
          (lock.subtotal - lock.baseFare - lock.distanceFare - lock.timeFare)
              .clamp(0.0, double.infinity);
      rows.add(
        _buildDetailRow(
          'Demand (${lock.demandMultiplier.toStringAsFixed(1)}x)',
          'Rs. ${demandAmount.toStringAsFixed(0)}',
          demandAmount,
          AppTheme.accentOrange,
        ),
      );
    }

    final promoDiscount = lock?.promoDiscount ?? fare.promoDiscount;
    if (promoDiscount > 0) {
      rows.add(
        _buildDetailRow(
          'Promo Discount',
          '- Rs. ${promoDiscount.toStringAsFixed(0)}',
          -promoDiscount,
          AppTheme.errorRed,
          isDiscount: true,
        ),
      );
    }

    return rows;
  }

  Widget _buildDetailRow(
    String label,
    String value,
    double amount,
    Color color, {
    bool isDiscount = false,
    bool isTotal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: isTotal ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontWeight:
                  isTotal || isDiscount ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          Text(
            amount < 0 ? '- Rs. ${(-amount).toStringAsFixed(0)}' : value,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: isDiscount
                  ? AppTheme.errorRed
                  : (isTotal ? AppTheme.primaryGreen : AppTheme.textPrimary),
              fontWeight:
                  isTotal || isDiscount ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalRow(String label, double amount, bool locked,
      {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.textPrimary,
            ),
          ),
          Text(
            'Rs. ${amount.toStringAsFixed(0)}',
            style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: locked ? AppTheme.primaryGreen : AppTheme.errorRed,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentSection(Ride ride, RideProvider rideProvider) {
    final payment = ride.payment;
    final methodName = _getPaymentMethodName(payment.method);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Payment',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _getMethodColor(payment.method).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _getMethodIcon(payment.method),
                  color: _getMethodColor(payment.method),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      methodName,
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      payment.status.name.toUpperCase(),
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: payment.status == PaymentStatus.completed
                            ? AppTheme.successGreen
                            : AppTheme.textSecondary,
                        fontWeight: FontWeight.w500,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Rs. ${ride.fare.total.toStringAsFixed(0)}',
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusSection(Ride ride, RideProvider rideProvider) {
    final status = ride.status;
    final isCancelled = ride.isCancelled;
    final cancellationFee = ride.fare.cancellationFee;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trip Status',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _getStatusColor(status).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _getStatusIcon(status),
                  color: _getStatusColor(status),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getStatusText(status),
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _getStatusColor(status),
                      ),
                    ),
                    Text(
                      _getStatusSubtitle(status, rideProvider),
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isCancelled && cancellationFee > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.errorRed.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.errorRed.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.cancel,
                    color: AppTheme.errorRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cancellation Fee',
                          style:
                              AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.errorRed,
                          ),
                        ),
                        Text(
                          'Rs. ${cancellationFee.toStringAsFixed(0)} charged',
                          style:
                              AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLedgerSection(RideProvider rideProvider) {
    final ledger = rideProvider.ledger;

    if (ledger.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.history,
                color: AppTheme.primaryGreen,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Ledger Entries',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...ledger.map((entry) => _buildLedgerRow(entry)).toList(),
        ],
      ),
    );
  }

  Widget _buildLedgerRow(LedgerEntry entry) {
    final isRefund = entry.type == LedgerType.refund;
    final color = isRefund ? AppTheme.successGreen : AppTheme.errorRed;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isRefund ? Icons.arrow_downward : Icons.arrow_upward,
              color: color,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.description,
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  _formatDate(entry.date),
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${isRefund ? '+' : '-'}Rs. ${entry.amount.toStringAsFixed(0)}',
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _getPaymentMethodName(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return 'Cash';
      case PaymentMethod.wallet:
        return 'Wallet';
      case PaymentMethod.card:
        return 'Card';
      case PaymentMethod.upi:
        return 'UPI';
      case PaymentMethod.bankTransfer:
        return 'Bank Transfer';
      case PaymentMethod.easypaisa:
        return 'EasyPaisa';
      case PaymentMethod.jazzcash:
        return 'JazzCash';
    }
  }

  IconData _getMethodIcon(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return Icons.money;
      case PaymentMethod.wallet:
        return Icons.account_balance_wallet;
      case PaymentMethod.card:
        return Icons.credit_card;
      case PaymentMethod.upi:
        return Icons.phone_android;
      case PaymentMethod.bankTransfer:
        return Icons.account_balance;
      case PaymentMethod.easypaisa:
        return Icons.payment;
      case PaymentMethod.jazzcash:
        return Icons.account_balance;
    }
  }

  Color _getMethodColor(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return Colors.green;
      case PaymentMethod.wallet:
        return AppTheme.primaryGreen;
      case PaymentMethod.card:
        return Colors.blue;
      case PaymentMethod.upi:
        return const Color(0xFF6A1B9A);
      case PaymentMethod.bankTransfer:
        return const Color(0xFF1565C0);
      case PaymentMethod.easypaisa:
        return const Color(0xFF00A651);
      case PaymentMethod.jazzcash:
        return const Color(0xFF0066CC);
    }
  }

  Color _getStatusColor(RideStatus status) {
    switch (status) {
      case RideStatus.completed:
        return AppTheme.successGreen;
      case RideStatus.cancelled:
        return AppTheme.errorRed;
      case RideStatus.inProgress:
        return Colors.blue;
      case RideStatus.driverArrived:
        return AppTheme.accentOrange;
      case RideStatus.driverArriving:
        return AppTheme.accentOrange;
      case RideStatus.accepted:
        return AppTheme.accentOrange;
      case RideStatus.searching:
        return AppTheme.textSecondary;
      case RideStatus.requested:
        return AppTheme.textSecondary;
      case RideStatus.disputed:
        return AppTheme.errorRed;
    }
  }

  IconData _getStatusIcon(RideStatus status) {
    switch (status) {
      case RideStatus.completed:
        return Icons.check_circle;
      case RideStatus.cancelled:
        return Icons.cancel;
      case RideStatus.inProgress:
        return Icons.directions_car;
      case RideStatus.driverArrived:
        return Icons.location_on;
      case RideStatus.driverArriving:
        return Icons.location_on;
      case RideStatus.accepted:
        return Icons.check_circle;
      case RideStatus.searching:
        return Icons.search;
      case RideStatus.requested:
        return Icons.access_time;
      case RideStatus.disputed:
        return Icons.help;
    }
  }

  String _getStatusText(RideStatus status) {
    switch (status) {
      case RideStatus.completed:
        return 'Trip Completed';
      case RideStatus.cancelled:
        return 'Trip Cancelled';
      case RideStatus.inProgress:
        return 'Trip In Progress';
      case RideStatus.driverArrived:
        return 'Driver Arrived';
      case RideStatus.driverArriving:
        return 'Driver Arriving';
      case RideStatus.accepted:
        return 'Ride Accepted';
      case RideStatus.searching:
        return 'Searching for Driver';
      case RideStatus.requested:
        return 'Ride Requested';
      case RideStatus.disputed:
        return 'Trip Disputed';
    }
  }

  String _getStatusSubtitle(RideStatus status, RideProvider rideProvider) {
    switch (status) {
      case RideStatus.completed:
        return 'Your ride has been completed successfully.';
      case RideStatus.cancelled:
        return 'The ride was cancelled.';
      case RideStatus.inProgress:
        return 'The ride is currently in progress.';
      case RideStatus.driverArrived:
        return 'The driver has arrived at pickup.';
      case RideStatus.driverArriving:
        return 'The driver is on the way.';
      case RideStatus.accepted:
        return 'A driver has accepted your ride.';
      case RideStatus.searching:
        return 'Looking for available drivers nearby.';
      case RideStatus.requested:
        return 'Your ride request is pending.';
      case RideStatus.disputed:
        return 'This ride is under dispute.';
    }
  }

  String _formatDate(DateTime date) {
    return DateFormat('MMM d, yyyy \u2022 h:mm a').format(date);
  }
}
