import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../providers/wallet_provider.dart';

class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Payment Methods'),
        centerTitle: true,
        elevation: 0,
      ),
      body: Consumer<WalletProvider>(
        builder: (context, walletProvider, _) {
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionHeader('Saved Methods'),
                      const SizedBox(height: 12),
                      _buildSavedMethods(walletProvider),
                      const SizedBox(height: 24),
                      _buildSectionHeader('Other Methods'),
                      const SizedBox(height: 12),
                      _buildOtherMethods(walletProvider),
                    ],
                  ),
                ),
              ),
              _buildAddCardButton(walletProvider),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: AppTheme.textSecondary,
      ),
    );
  }

  Widget _buildSavedMethods(WalletProvider walletProvider) {
    if (walletProvider.paymentMethods.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Center(
          child: Text(
            'No saved cards yet',
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
        ),
      );
    }

    return Column(
      children: walletProvider.paymentMethods.map((method) {
        final isDefault = method['isDefault'] == true;
        return _buildPaymentMethodCard(
          method: method,
          isDefault: isDefault,
          isSaved: true,
          walletProvider: walletProvider,
        );
      }).toList(),
    );
  }

  Widget _buildOtherMethods(WalletProvider walletProvider) {
    final otherMethods = [
      PaymentMethodData(
        id: 'cash',
        name: 'Cash',
        detail: 'Pay directly to driver',
        icon: Icons.money,
        color: Colors.green,
        isDefault: false,
        isSaved: false,
      ),
      PaymentMethodData(
        id: 'jazzcash',
        name: 'JazzCash',
        detail: 'Pay via JazzCash account',
        icon: Icons.account_balance,
        color: const Color(0xFF0066CC),
        isDefault: false,
        isSaved: false,
        customIcon: const _JazzCashIcon(),
      ),
      PaymentMethodData(
        id: 'easypaisa',
        name: 'EasyPaisa',
        detail: 'Pay via EasyPaisa account',
        icon: Icons.payment,
        color: const Color(0xFF00A651),
        isDefault: false,
        isSaved: false,
        customIcon: const _EasyPaisaIcon(),
      ),
      PaymentMethodData(
        id: 'card',
        name: 'Card',
        detail: 'Add Debit/Credit Card',
        icon: Icons.credit_card,
        color: Colors.blue,
        isDefault: false,
        isSaved: false,
      ),
    ];

    final defaultMethodId =
        walletProvider.getDefaultPaymentMethod()?['id'] as String?;

    return Column(
      children: otherMethods.map((method) {
        final isDefault = defaultMethodId == method.id && method.id != 'cash';
        return _buildPaymentMethodCard(
          method: method.toMap(),
          isDefault: isDefault,
          isSaved: method.isSaved,
          walletProvider: walletProvider,
          customIcon: method.customIcon,
        );
      }).toList(),
    );
  }

  Widget _buildPaymentMethodCard({
    required Map<String, dynamic> method,
    required bool isDefault,
    required bool isSaved,
    required WalletProvider walletProvider,
    Widget? customIcon,
  }) {
    final id = method['id'] as String? ?? '';
    final name = method['name'] as String? ?? method['type'] as String? ?? '';
    final detail = method['detail'] as String? ??
        (method['last4'] != null ? '•••• ${method['last4']}' : '');
    final icon = _getMethodIcon(name);
    final color = _getMethodColor(name);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDefault ? AppTheme.primaryGreen : Colors.grey.shade200,
          width: isDefault ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: customIcon != null
                ? Center(child: customIcon)
                : Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      name,
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (isDefault) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check,
                                color: AppTheme.primaryGreen, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              'Default',
                              style: AppTheme.lightTheme.textTheme.labelSmall
                                  ?.copyWith(
                                color: AppTheme.primaryGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (isDefault)
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 16),
            )
          else
            InkWell(
              onTap: () => _setAsDefault(walletProvider, id),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.grey.shade400, width: 2),
                ),
              ),
            ),
          if (isSaved) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: () => _showDeleteDialog(walletProvider, id),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.all(8),
                child: Icon(
                  Icons.delete_outline,
                  color: AppTheme.errorRed,
                  size: 20,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAddCardButton(WalletProvider walletProvider) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Colors.grey.shade200),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => _showAddCardDialog(walletProvider),
          icon: const Icon(Icons.add, size: 22),
          label: const Text('Add New Card'),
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
    );
  }

  void _setAsDefault(WalletProvider walletProvider, String methodId) {
    walletProvider.setDefaultPaymentMethod(methodId);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Default payment method updated'),
        backgroundColor: AppTheme.successGreen,
      ),
    );
  }

  void _showDeleteDialog(WalletProvider walletProvider, String methodId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Payment Method?'),
        content:
            const Text('Are you sure you want to delete this payment method?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              walletProvider.removePaymentMethod(methodId);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Payment method deleted'),
                  backgroundColor: AppTheme.successGreen,
                ),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorRed),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showAddCardDialog(WalletProvider walletProvider) {
    final cardNumberController = TextEditingController();
    final expiryController = TextEditingController();
    final cvvController = TextEditingController();
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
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
                child: Form(
                  key: formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Add New Card',
                        style: AppTheme.lightTheme.textTheme.headlineSmall
                            ?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your card details are encrypted and secure',
                        style:
                            AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'Cardholder Name',
                          hintText: 'John Doe',
                          prefixIcon: Icon(Icons.person),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Enter cardholder name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: cardNumberController,
                        decoration: const InputDecoration(
                          labelText: 'Card Number',
                          hintText: '1234 5678 9012 3456',
                          prefixIcon: Icon(Icons.credit_card),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Enter card number';
                          }
                          if (value.replaceAll(' ', '').length < 16) {
                            return 'Enter valid 16-digit card number';
                          }
                          return null;
                        },
                        onChanged: (value) {
                          final formatted = value.replaceAll(' ', '');
                          if (formatted.length > 16) return;
                          final newValue = formatted
                              .replaceAllMapped(
                                RegExp(r'.{4}'),
                                (match) => '${match.group(0)} ',
                              )
                              .trim();
                          if (newValue != value) {
                            cardNumberController.value =
                                cardNumberController.value.copyWith(
                              text: newValue,
                              selection: TextSelection.collapsed(
                                  offset: newValue.length),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: expiryController,
                              decoration: const InputDecoration(
                                labelText: 'Expiry (MM/YY)',
                                hintText: '12/25',
                                prefixIcon: Icon(Icons.calendar_today),
                              ),
                              keyboardType: TextInputType.datetime,
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Enter expiry';
                                }
                                if (!RegExp(r'^\d{2}/\d{2}$').hasMatch(value)) {
                                  return 'Invalid format';
                                }
                                return null;
                              },
                              onChanged: (value) {
                                final digits = value.replaceAll('/', '');
                                if (digits.length >= 2) {
                                  final month = digits.substring(0, 2);
                                  final year = digits.length > 2
                                      ? digits.substring(2)
                                      : '';
                                  expiryController.value =
                                      expiryController.value.copyWith(
                                    text:
                                        '$month${year.isNotEmpty ? '/$year' : ''}',
                                    selection: TextSelection.collapsed(
                                        offset:
                                            '$month${year.isNotEmpty ? '/$year' : ''}'
                                                .length),
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              controller: cvvController,
                              decoration: const InputDecoration(
                                labelText: 'CVV',
                                hintText: '123',
                                prefixIcon: Icon(Icons.lock),
                              ),
                              keyboardType: TextInputType.number,
                              obscureText: true,
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Enter CVV';
                                }
                                if (value.length < 3) {
                                  return 'Invalid CVV';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            if (formKey.currentState!.validate()) {
                              final cardNumber =
                                  cardNumberController.text.replaceAll(' ', '');
                              walletProvider.addPaymentMethod({
                                'type': 'card',
                                'last4':
                                    cardNumber.substring(cardNumber.length - 4),
                                'brand': _getCardBrand(cardNumber),
                                'expiry': expiryController.text,
                                'name': nameController.text,
                              });
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content:
                                      const Text('Card added successfully!'),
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
                            'Save Card',
                            style: AppTheme.lightTheme.textTheme.labelLarge
                                ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getCardBrand(String cardNumber) {
    if (cardNumber.startsWith('4')) return 'Visa';
    if (cardNumber.startsWith('5')) return 'Mastercard';
    if (cardNumber.startsWith('3')) return 'Amex';
    return 'Card';
  }

  IconData _getMethodIcon(String name) {
    switch (name.toLowerCase()) {
      case 'cash':
        return Icons.money;
      case 'jazzcash':
        return Icons.account_balance;
      case 'easypaisa':
        return Icons.payment;
      case 'card':
        return Icons.credit_card;
      default:
        return Icons.payment;
    }
  }

  Color _getMethodColor(String name) {
    switch (name.toLowerCase()) {
      case 'cash':
        return Colors.green;
      case 'jazzcash':
        return const Color(0xFF0066CC);
      case 'easypaisa':
        return const Color(0xFF00A651);
      case 'card':
        return Colors.blue;
      default:
        return AppTheme.primaryGreen;
    }
  }
}

class PaymentMethodData {
  final String id;
  final String name;
  final String detail;
  final IconData icon;
  final Color color;
  final bool isDefault;
  final bool isSaved;
  final Widget? customIcon;

  PaymentMethodData({
    required this.id,
    required this.name,
    required this.detail,
    required this.icon,
    required this.color,
    this.isDefault = false,
    this.isSaved = false,
    this.customIcon,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'detail': detail,
    };
  }
}

class _JazzCashIcon extends StatelessWidget {
  const _JazzCashIcon();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'JC',
      style: TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _EasyPaisaIcon extends StatelessWidget {
  const _EasyPaisaIcon();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'EP',
      style: TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}
