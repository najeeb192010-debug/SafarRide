import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../app_theme.dart';
import '../providers/wallet_provider.dart';
import '../routes.dart';
import '../models/promo_model.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen>
    with TickerProviderStateMixin {
  late AnimationController _balanceController;
  late Animation<double> _balanceAnimation;
  int _selectedTab = 0; // 0 = Passenger Wallet, 1 = Driver Earnings

  @override
  void initState() {
    super.initState();
    _balanceController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _balanceAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _balanceController, curve: Curves.easeOutCubic),
    );
    _balanceController.forward();
  }

  @override
  void dispose() {
    _balanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Wallet'),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.history, size: 24),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.wallet),
            tooltip: 'Transaction History',
          ),
        ],
      ),
      body: Consumer<WalletProvider>(
        builder: (context, wallet, _) {
          return Column(
            children: [
              _buildBalanceCard(wallet),
              _buildReferralCard(),
              _buildTabSelector(),
              _buildActionButtons(wallet),
              _buildTransactionHeader(),
              Expanded(
                child: wallet.transactions.isEmpty
                    ? _buildEmptyState()
                    : _buildTransactionList(wallet),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBalanceCard(WalletProvider wallet) {
    final isDriver = _selectedTab == 1;
    final balance = isDriver ? wallet.driverEarnings : wallet.balance;
    final label = isDriver ? 'Total Earnings' : 'Current Balance';
    final subtitle =
        isDriver ? 'Base Fare + 6% Bonus = Total Earnings' : 'Wallet is active';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: isDriver
            ? LinearGradient(
                colors: [AppTheme.primaryGreen, AppTheme.primaryGreenDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryGreen.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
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
                child: Icon(
                  isDriver ? Icons.attach_money : Icons.account_balance_wallet,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                label,
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedBuilder(
            animation: _balanceAnimation,
            builder: (context, child) {
              final displayBalance = balance * _balanceAnimation.value;
              return Text(
                'Rs. ${NumberFormat('#,##,##0.00').format(displayBalance)}',
                style: AppTheme.lightTheme.textTheme.displayLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 40,
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.check_circle,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                subtitle,
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          if (isDriver) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildEarningBreakdown(
                      'Base Fare',
                      wallet.driverBaseFare,
                      Icons.monetization_on,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 40,
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                  Expanded(
                    child: _buildEarningBreakdown(
                      'Bonus 6%',
                      wallet.driverBonus,
                      Icons.card_giftcard,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 40,
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                  Expanded(
                    child: _buildEarningBreakdown(
                      'Total',
                      wallet.driverEarnings,
                      Icons.check_circle,
                      isTotal: true,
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

  Widget _buildEarningBreakdown(String label, double amount, IconData icon,
      {bool isTotal = false}) {
    return Column(
      children: [
        Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: 20),
        const SizedBox(height: 4),
        Text(
          label,
          style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
            color: Colors.white.withValues(alpha: 0.8),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Rs. ${NumberFormat('#,##,##0.00').format(amount)}',
          style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildReferralCard() {
    final referral = Referral(
      referralCode: 'SANA123',
      referralCount: 5,
      totalReferralEarning: 500,
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
      isActive: true,
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.primaryGreen, AppTheme.primaryGreenDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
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
                  Icons.card_giftcard,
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
                      'Mera Referral Code',
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    Text(
                      referral.referralCode,
                      style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content:
                              Text('Code copied: ${referral.referralCode}'),
                          backgroundColor: AppTheme.successGreen,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, color: Colors.white, size: 20),
                    tooltip: 'Copy Code',
                  ),
                  IconButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Share ${referral.referralCode}'),
                          backgroundColor: AppTheme.primaryGreen,
                        ),
                      );
                    },
                    icon:
                        const Icon(Icons.share, color: Colors.white, size: 20),
                    tooltip: 'Share Code',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Dost ko bhejo, dono ko Rs. 100 milega',
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Total Doston ne use kiya',
                        style:
                            AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${referral.referralCount}',
                        style: AppTheme.lightTheme.textTheme.headlineSmall
                            ?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Total Referral Earning',
                        style:
                            AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Rs. ${NumberFormat('#,##,##0').format(referral.totalReferralEarning)}',
                        style: AppTheme.lightTheme.textTheme.headlineSmall
                            ?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = 0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _selectedTab == 0
                      ? AppTheme.primaryGreen
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.person,
                      size: 18,
                      color: _selectedTab == 0
                          ? Colors.white
                          : AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Passenger',
                      style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                        color: _selectedTab == 0
                            ? Colors.white
                            : AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = 1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _selectedTab == 1
                      ? AppTheme.primaryGreen
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.local_taxi,
                      size: 18,
                      color: _selectedTab == 1
                          ? Colors.white
                          : AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Driver',
                      style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                        color: _selectedTab == 1
                            ? Colors.white
                            : AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(WalletProvider wallet) {
    if (_selectedTab == 1) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: () => _showAddMoneyBottomSheet(),
              icon: const Icon(Icons.add, size: 20),
              label: const Text('Add Money'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 2,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.paymentMethods),
              icon: const Icon(Icons.credit_card, size: 20),
              label: const Text('Methods'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primaryGreen,
                side: const BorderSide(color: AppTheme.primaryGreen, width: 2),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionHeader() {
    final title = _selectedTab == 0
        ? 'Passenger Transactions'
        : 'Driver Earnings History';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Row(
        children: [
          Text(
            title,
            style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: () {},
            child: Text(
              'View All',
              style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    if (_selectedTab == 1) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.local_taxi,
                  size: 50,
                  color: AppTheme.primaryGreen,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'No rides completed yet',
                style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Complete rides to see earnings',
                style: AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.account_balance_wallet,
                size: 50,
                color: AppTheme.primaryGreen,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Wallet khali hai',
              style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Add Money karo',
              style: AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => _showAddMoneyBottomSheet(),
              icon: const Icon(Icons.add),
              label: const Text('Add Money'),
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionList(WalletProvider wallet) {
    final transactions = _selectedTab == 0
        ? wallet.transactions
            .where((t) => t['type'] != 'driver_earning')
            .toList()
        : wallet.transactions
            .where((t) => t['type'] == 'driver_earning')
            .toList();

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: transactions.length,
      itemBuilder: (context, index) {
        final txn = transactions[index];
        return _buildTransactionCard(txn);
      },
    );
  }

  Widget _buildTransactionCard(Map<String, dynamic> txn) {
    final isCredit = txn['type'] == 'credit' ||
        txn['type'] == 'driver_earning' ||
        txn['type'] == 'referral_bonus';
    final amount = (txn['amount'] as num).toDouble();
    final date =
        DateTime.tryParse(txn['date'] as String? ?? '') ?? DateTime.now();
    final description = txn['description'] as String? ?? '';
    final method = txn['paymentMethod'] as String? ?? 'Wallet';
    final fareBreakdown = txn['fareBreakdown'] as Map<String, dynamic>?;
    final isDriverEarning = txn['type'] == 'driver_earning';
    final isCancellation = txn['type'] == 'cancellation_fee';
    final isReferralBonus = txn['type'] == 'referral_bonus';

    return GestureDetector(
      onTap: () => _showTransactionDetail(txn),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color:
                        (isCredit ? AppTheme.successGreen : AppTheme.errorRed)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                    color: isCredit ? AppTheme.successGreen : AppTheme.errorRed,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isReferralBonus
                            ? 'Referral Bonus +Rs. ${NumberFormat('#,##,##0').format(amount)}'
                            : description,
                        style:
                            AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            _formatDate(date),
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _getMethodColor(method)
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              method,
                              style: AppTheme.lightTheme.textTheme.labelSmall
                                  ?.copyWith(
                                color: _getMethodColor(method),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isCredit ? '+' : '-'}Rs. ${NumberFormat('#,##,##0.00').format(amount)}',
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isCredit
                            ? AppTheme.successGreen
                            : AppTheme.errorRed,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCredit ? 'Added' : 'Deducted',
                      style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right,
                  color: Colors.grey.shade400,
                  size: 20,
                ),
              ],
            ),
            if (fareBreakdown != null) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _buildFareBreakdownPreview(
                  fareBreakdown, isDriverEarning, isCancellation),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFareBreakdownPreview(
      Map<String, dynamic> fare, bool isDriver, bool isCancellation) {
    final baseFare = (fare['baseFare'] as num?)?.toDouble() ?? 0.0;
    final pickupCharge = (fare['pickupCharge'] as num?)?.toDouble() ?? 0.0;
    final waitingCharge = (fare['waitingCharge'] as num?)?.toDouble() ?? 0.0;
    final nightSurcharge = (fare['nightSurcharge'] as num?)?.toDouble() ?? 0.0;
    final promoDiscount = (fare['promoDiscount'] as num?)?.toDouble() ?? 0.0;
    final passengerDiscount =
        (fare['passengerDiscount'] as num?)?.toDouble() ?? 0.0;
    final driverBonus = (fare['driverBonus'] as num?)?.toDouble() ?? 0.0;
    final driverEarning = (fare['driverEarning'] as num?)?.toDouble() ?? 0.0;
    final passengerPay = (fare['passengerPay'] as num?)?.toDouble() ?? 0.0;

    if (isCancellation) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.errorRed.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.errorRed.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(Icons.cancel, color: AppTheme.errorRed, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cancellation Fee',
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.errorRed,
                    ),
                  ),
                  Text(
                    'Driver arrived - Rs. 100 charged',
                    style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Rs. 100',
              style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppTheme.errorRed,
              ),
            ),
          ],
        ),
      );
    }

    if (isDriver) {
      return Column(
        children: [
          _buildDetailLine('Base Fare', 'Rs. ${baseFare.toStringAsFixed(0)}',
              AppTheme.textPrimary),
          if (pickupCharge > 0)
            _buildDetailLine('Pickup Charge',
                'Rs. ${pickupCharge.toStringAsFixed(0)}', Colors.orange),
          if (waitingCharge > 0)
            _buildDetailLine('Waiting Charge',
                'Rs. ${waitingCharge.toStringAsFixed(0)}', Colors.orange),
          if (nightSurcharge > 0)
            _buildDetailLine('Night Surcharge',
                'Rs. ${nightSurcharge.toStringAsFixed(0)}', AppTheme.errorRed),
          const Divider(height: 12),
          _buildDetailLine(
              'Total Base',
              'Rs. ${(baseFare + pickupCharge + waitingCharge + nightSurcharge).toStringAsFixed(0)}',
              AppTheme.textPrimary),
          _buildDetailLine('Driver Bonus (+6%)',
              '+ Rs. ${driverBonus.toStringAsFixed(0)}', AppTheme.successGreen),
          _buildDetailLine('Your Earning',
              'Rs. ${driverEarning.toStringAsFixed(0)}', AppTheme.primaryGreen,
              isTotal: true),
        ],
      );
    }

    return Column(
      children: [
        _buildDetailLine('Base Fare', 'Rs. ${baseFare.toStringAsFixed(0)}',
            AppTheme.textPrimary),
        if (pickupCharge > 0)
          _buildDetailLine('Pickup Charge',
              'Rs. ${pickupCharge.toStringAsFixed(0)}', Colors.orange),
        if (waitingCharge > 0)
          _buildDetailLine('Waiting Charge',
              'Rs. ${waitingCharge.toStringAsFixed(0)}', Colors.orange),
        if (nightSurcharge > 0)
          _buildDetailLine('Night Surcharge',
              'Rs. ${nightSurcharge.toStringAsFixed(0)}', AppTheme.errorRed),
        if (promoDiscount > 0)
          _buildDetailLine(
              'Promo Discount',
              '- Rs. ${promoDiscount.toStringAsFixed(0)}',
              AppTheme.successGreen),
        const Divider(height: 12),
        _buildDetailLine(
            'Subtotal',
            'Rs. ${(baseFare + pickupCharge + waitingCharge + nightSurcharge - promoDiscount).toStringAsFixed(0)}',
            AppTheme.textPrimary),
        _buildDetailLine(
            'Passenger Discount (-10%)',
            '- Rs. ${passengerDiscount.toStringAsFixed(0)}',
            AppTheme.successGreen),
        const Divider(height: 12),
        _buildDetailLine('You Paid', 'Rs. ${passengerPay.toStringAsFixed(0)}',
            AppTheme.primaryGreen,
            isTotal: true),
        _buildDetailLine(
            'You Saved',
            'Rs. ${passengerDiscount.toStringAsFixed(0)} (10%)',
            AppTheme.successGreen,
            isTotal: false),
      ],
    );
  }

  Widget _buildDetailLine(String label, String value, Color color,
      {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
              fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
              color: isTotal ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontSize: isTotal ? 14 : 12,
            ),
          ),
          Text(
            value,
            style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
              color: color,
              fontSize: isTotal ? 14 : 12,
            ),
          ),
        ],
      ),
    );
  }

  void _showAddMoneyBottomSheet() {
    final amountController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String selectedMethod = 'Card';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          height: MediaQuery.of(context).size.height * 0.65,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add Money to Wallet',
                      style:
                          AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Minimum Rs. 100',
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Form(
                      key: formKey,
                      child: TextFormField(
                        controller: amountController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Amount',
                          prefixText: 'Rs. ',
                          hintText: 'Enter amount',
                          prefixIcon: const Icon(Icons.currency_rupee),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter amount';
                          }
                          final amount = double.tryParse(value);
                          if (amount == null || amount < 100) {
                            return 'Minimum Rs. 100';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Payment Method',
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: ['Card', 'JazzCash', 'EasyPaisa', 'Wallet']
                          .map((method) {
                        final isSelected = selectedMethod == method;
                        return GestureDetector(
                          onTap: () =>
                              setModalState(() => selectedMethod = method),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppTheme.primaryGreen.withValues(alpha: 0.1)
                                  : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppTheme.primaryGreen
                                    : Colors.grey.shade300,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _getMethodIcon(method, isSelected),
                                const SizedBox(width: 8),
                                Text(
                                  method,
                                  style: AppTheme
                                      .lightTheme.textTheme.bodyMedium
                                      ?.copyWith(
                                    color: isSelected
                                        ? AppTheme.primaryGreen
                                        : AppTheme.textPrimary,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          if (formKey.currentState!.validate()) {
                            final amount = double.parse(amountController.text);
                            context.read<WalletProvider>().addMoney(amount);
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Rs. ${amount.toStringAsFixed(0)} added to wallet'),
                                backgroundColor: AppTheme.successGreen,
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text(
                          'Add Money',
                          style: AppTheme.lightTheme.textTheme.labelLarge
                              ?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Quick Add: ',
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        ...[100, 200, 500, 1000].map((amt) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: OutlinedButton(
                              onPressed: () {
                                amountController.text = amt.toString();
                              },
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              child: Text(
                                'Rs. $amt',
                                style: AppTheme.lightTheme.textTheme.labelMedium
                                    ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTransactionDetail(Map<String, dynamic> txn) {
    final isCredit = txn['type'] == 'credit' ||
        txn['type'] == 'driver_earning' ||
        txn['type'] == 'referral_bonus';
    final amount = (txn['amount'] as num).toDouble();
    final date =
        DateTime.tryParse(txn['date'] as String? ?? '') ?? DateTime.now();
    final description = txn['description'] as String? ?? '';
    final method = txn['paymentMethod'] as String? ?? 'Wallet';
    final txnId = txn['id'] as String? ?? '';
    final fareBreakdown = txn['fareBreakdown'] as Map<String, dynamic>?;
    final isDriverEarning = txn['type'] == 'driver_earning';
    final isCancellation = txn['type'] == 'cancellation_fee';
    final isReferralBonus = txn['type'] == 'referral_bonus';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: (isCredit
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed)
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            isCredit
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                            color: isCredit
                                ? AppTheme.successGreen
                                : AppTheme.errorRed,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isReferralBonus
                                    ? 'Referral Bonus +Rs. ${NumberFormat('#,##,##0').format(amount)}'
                                    : description,
                                style: AppTheme.lightTheme.textTheme.titleLarge
                                    ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatDateTime(date),
                                style: AppTheme.lightTheme.textTheme.bodyMedium
                                    ?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${isCredit ? '+' : '-'}Rs. ${NumberFormat('#,##,##0.00').format(amount)}',
                          style: AppTheme.lightTheme.textTheme.headlineSmall
                              ?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isCredit
                                ? AppTheme.successGreen
                                : AppTheme.errorRed,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _buildDetailRow('Transaction ID', txnId),
                    _buildDetailRow(
                        'Type',
                        isDriverEarning
                            ? 'Driver Earning'
                            : (isReferralBonus
                                ? 'Referral Bonus'
                                : (isCredit
                                    ? 'Credit (Added)'
                                    : 'Debit (Deducted)'))),
                    _buildDetailRow('Payment Method', method),
                    _buildDetailRow('Status', 'Completed',
                        color: AppTheme.successGreen),
                    const SizedBox(height: 16),
                    if (fareBreakdown != null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Fare Breakdown',
                              style: AppTheme.lightTheme.textTheme.titleMedium
                                  ?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _buildFareBreakdownPreview(
                                fareBreakdown, isDriverEarning, isCancellation),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Details',
                            style: AppTheme.lightTheme.textTheme.titleMedium
                                ?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isDriverEarning
                                ? 'Earnings from completed ride. Company commission: 0%. Driver bonus: 6%.'
                                : isCancellation
                                    ? 'Cancellation fee charged after driver arrival. Paid to driver.'
                                    : isReferralBonus
                                        ? 'Referral bonus earned. Rs. 100 added to wallet for referring a friend.'
                                        : isCredit
                                            ? 'Money added to your SafarRide wallet via $method'
                                            : 'Amount deducted for: $description',
                            style: AppTheme.lightTheme.textTheme.bodyMedium
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          Text(
            value,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: color ?? AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final txnDate = DateTime(date.year, date.month, date.day);

    if (txnDate == today) {
      return 'Today, ${DateFormat('hh:mm a').format(date)}';
    } else if (txnDate == yesterday) {
      return 'Yesterday, ${DateFormat('hh:mm a').format(date)}';
    } else {
      return DateFormat('dd MMM yyyy, hh:mm a').format(date);
    }
  }

  String _formatDateTime(DateTime date) {
    return DateFormat('dd MMM yyyy, hh:mm a').format(date);
  }

  Color _getMethodColor(String method) {
    switch (method.toLowerCase()) {
      case 'jazzcash':
        return const Color(0xFF0066CC);
      case 'easypaisa':
        return const Color(0xFF00A651);
      case 'card':
        return Colors.blue;
      case 'wallet':
        return AppTheme.primaryGreen;
      case 'cash':
        return Colors.green;
      default:
        return AppTheme.primaryGreen;
    }
  }

  Widget _getMethodIcon(String method, bool isSelected) {
    Color color = isSelected ? _getMethodColor(method) : Colors.grey;
    switch (method.toLowerCase()) {
      case 'jazzcash':
        return Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Center(
            child: Text(
              'JC',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.bold),
            ),
          ),
        );
      case 'easypaisa':
        return Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Center(
            child: Text(
              'EP',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.bold),
            ),
          ),
        );
      case 'card':
        return Icon(Icons.credit_card, color: color, size: 18);
      case 'wallet':
        return Icon(Icons.account_balance_wallet, color: color, size: 18);
      default:
        return Icon(Icons.payment, color: color, size: 18);
    }
  }
}
