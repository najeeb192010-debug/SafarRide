import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/ride_provider.dart';
import '../routes.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  late final TextEditingController _promoController;

  final List<RideTypeInfo> _rideTypes = [
    RideTypeInfo(
      type: 'Bike',
      icon: Icons.two_wheeler,
      baseFare: 50,
      perKm: 15,
      minimum: 220,
      time: '2-4 min',
      seats: 1,
      color: AppTheme.primaryGreen,
    ),
    RideTypeInfo(
      type: 'Mini',
      icon: Icons.directions_car,
      baseFare: 100,
      perKm: 30,
      minimum: 390,
      time: '3-5 min',
      seats: 4,
      color: Colors.blue,
    ),
    RideTypeInfo(
      type: 'Economy',
      icon: Icons.directions_car,
      baseFare: 120,
      perKm: 35,
      minimum: 490,
      time: '3-5 min',
      seats: 4,
      color: Colors.indigo,
    ),
    RideTypeInfo(
      type: 'Comfort',
      icon: Icons.directions_car,
      baseFare: 150,
      perKm: 45,
      minimum: 650,
      time: '4-6 min',
      seats: 4,
      color: Colors.purple,
    ),
    RideTypeInfo(
      type: 'Auto',
      icon: Icons.local_taxi,
      baseFare: 70,
      perKm: 20,
      minimum: 280,
      time: '3-5 min',
      seats: 3,
      color: Colors.orange,
    ),
    RideTypeInfo(
      type: 'XL',
      icon: Icons.directions_bus,
      baseFare: 200,
      perKm: 55,
      minimum: 790,
      time: '5-8 min',
      seats: 6,
      color: Colors.teal,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _promoController = TextEditingController();
  }

  @override
  void dispose() {
    _promoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: _buildAppBar(),
      drawer: _buildDrawer(),
      body: _selectedIndex == 0
          ? _buildHomeTab()
          : _selectedIndex == 1
              ? _buildHistoryTab()
              : _buildProfileTab(),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          final name =
              auth.user?.name.isNotEmpty == true ? auth.user!.name : 'najeeb';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hello, $name',
                style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Where to?',
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ],
          );
        },
      ),
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.menu, color: Colors.white),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.wallet_outlined, color: Colors.white),
          onPressed: () => Navigator.pushNamed(context, AppRoutes.wallet),
        ),
        IconButton(
          icon: const Icon(Icons.notifications_outlined, color: Colors.white),
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.notifications),
        ),
      ],
    );
  }

  Widget _safeSection(String name, Widget? Function() builder) {
    return _SafeSection(name: name, builder: builder);
  }

  Widget _buildDrawer() {
    return Drawer(
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          final user = auth.user;
          final name = user?.name.isNotEmpty == true ? user!.name : 'najeeb';
          final phone =
              user?.phone.isNotEmpty == true ? user!.phone : '03152254565';
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              DrawerHeader(
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'N',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      phone,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              _buildDrawerItem(Icons.person, 'Profile', AppRoutes.profile),
              _buildDrawerItem(
                  Icons.history, 'Ride History', AppRoutes.rideHistory),
              _buildDrawerItem(Icons.share, 'Invite & Earn Cash', null,
                  onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Invite Friends & Earn Cash coming soon')),
                );
              }),
              _buildDrawerItem(Icons.lock, 'Change Password', null, onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Change Password coming soon')),
                );
              }),
              const Divider(),
              _buildDrawerItem(Icons.logout, 'Sign Out', null,
                  iconColor: AppTheme.errorRed,
                  titleColor: AppTheme.errorRed, onTap: () {
                Navigator.pop(context);
                if (!auth.isLoading) {
                  auth.logout(context);
                }
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDrawerItem(
    IconData icon,
    String title,
    String? route, {
    Color? iconColor,
    Color? titleColor,
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor ?? AppTheme.primaryGreen),
      title: Text(
        title,
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          color: titleColor ?? AppTheme.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: onTap ??
          (route != null
              ? () {
                  Navigator.pop(context);
                  Navigator.pushNamed(context, route);
                }
              : null),
    );
  }

  Widget _buildHomeTab() {
    return Consumer<RideProvider>(
      builder: (context, rideProvider, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWhereToGoSearch(),
              const SizedBox(height: 20),
              _buildQuickOptions(),
              const SizedBox(height: 20),
              _buildInviteCard(),
              const SizedBox(height: 20),
              _buildBookRideCta(rideProvider),
              const SizedBox(height: 24),
              _safeSection('RideTypes', () => _buildRideTypes(rideProvider)),
              const SizedBox(height: 24),
              _safeSection('PromoBox', () => _buildPromoBox(rideProvider)),
              const SizedBox(height: 24),
              _safeSection(
                'QuoteSummary',
                () => _buildQuoteSummary(rideProvider),
              ),
              const SizedBox(height: 24),
              _safeSection(
                  'RequestRide', () => _buildRequestRideButton(rideProvider)),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWhereToGoSearch() {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final name =
            auth.user?.name.isNotEmpty == true ? auth.user!.name : 'najeeb';
        return Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hello, $name',
                            style: AppTheme.lightTheme.textTheme.titleMedium
                                ?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Where are you headed today?',
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.directions_car,
                        color: AppTheme.primaryGreen,
                        size: 24,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Enter destination',
                      hintStyle:
                          AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        color: AppTheme.primaryGreen,
                      ),
                      suffixIcon: const Icon(
                        Icons.chevron_right,
                        color: AppTheme.textSecondary,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.destination,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuickOptions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Options',
          style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 80,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _buildQuickOptionChip(Icons.home, 'Home'),
              const SizedBox(width: 12),
              _buildQuickOptionChip(Icons.work, 'Work'),
              const SizedBox(width: 12),
              _buildQuickOptionChip(Icons.access_time, 'Recent'),
              const SizedBox(width: 12),
              _buildQuickOptionChip(Icons.bookmark, 'Saved'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickOptionChip(IconData icon, String label) {
    return Container(
      width: 70,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppTheme.primaryGreen, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildInviteCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppTheme.accentGradient,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.share,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Invite Friends & Earn Cash',
                  style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Get Rs. 100 for every friend who rides',
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right,
            color: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _buildBookRideCta(RideProvider rideProvider) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: rideProvider.isLoading
            ? null
            : () => Navigator.pushNamed(context, AppRoutes.rideRequest),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: rideProvider.isLoading
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Text(
                'Book a Ride',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
      ),
    );
  }

  Widget _buildRideTypes(RideProvider rideProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose Your Ride',
          style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 160,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _rideTypes.length,
            itemBuilder: (context, index) {
              final rideType = _rideTypes[index];
              final isSelected =
                  rideProvider.selectedVehicleType == rideType.type;
              final fare = rideProvider.distanceKm > 0
                  ? rideProvider.calculateFare(
                      promoCode: rideProvider.appliedPromoCode)
                  : rideType.minimum.toDouble();

              return _buildRideTypeCard(rideType, isSelected, fare, () {
                rideProvider.selectVehicleType(rideType.type);
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRideTypeCard(
      RideTypeInfo rideType, bool isSelected, double fare, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 150,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? rideType.color : Colors.grey.shade200,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: rideType.color.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: rideType.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(rideType.icon, color: rideType.color, size: 24),
            ),
            const SizedBox(height: 12),
            Text(
              rideType.type,
              style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected ? rideType.color : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Rs. ${fare.toStringAsFixed(0)}',
              style: AppTheme.lightTheme.textTheme.displaySmall?.copyWith(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Icon(Icons.timer, size: 14, color: AppTheme.textSecondary),
                const SizedBox(width: 4),
                Text(
                  rideType.time,
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(Icons.people, size: 14, color: AppTheme.textSecondary),
                const SizedBox(width: 4),
                Text(
                  '${rideType.seats} seats',
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Base: Rs. ${rideType.baseFare} | Per KM: Rs. ${rideType.perKm}',
              style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoBox(RideProvider rideProvider) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_offer, color: AppTheme.primaryGreen, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Promo Code',
                  style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (rideProvider.appliedPromoCode != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Applied: ${rideProvider.appliedPromoCode}',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _promoController,
                    decoration: InputDecoration(
                      labelText: 'Enter Promo Code',
                      hintText: 'SAFAR50, FIRST100...',
                      prefixIcon:
                          Icon(Icons.discount, color: AppTheme.primaryGreen),
                    ),
                    onFieldSubmitted: (value) =>
                        _handleApplyPromo(rideProvider, value),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () =>
                      _handleApplyPromo(rideProvider, _promoController.text),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Apply',
                    style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (rideProvider.appliedPromoCode != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _handleRemovePromo(rideProvider),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Remove'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.errorRed,
                    side: const BorderSide(color: AppTheme.errorRed),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
            if (rideProvider.error != null) ...[
              const SizedBox(height: 8),
              Text(
                rideProvider.error!,
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.errorRed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _handleApplyPromo(RideProvider rideProvider, String rawCode) {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Enter a promo code first',
            style: AppTheme.lightTheme.textTheme.bodyMedium,
          ),
          backgroundColor: AppTheme.errorRed,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    rideProvider.applyPromoCode(code);
    if (rideProvider.appliedPromoCode == code) {
      _promoController.clear();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Promo applied: $code'),
          backgroundColor: AppTheme.primaryGreen,
          duration: const Duration(seconds: 2),
        ),
      );
    } else if (rideProvider.error != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(rideProvider.error!),
          backgroundColor: AppTheme.errorRed,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _handleRemovePromo(RideProvider rideProvider) {
    rideProvider.removePromoCode();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Promo removed'),
        backgroundColor: AppTheme.primaryGreen,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildQuoteSummary(RideProvider rideProvider) {
    final quote = rideProvider.fareQuote;
    final candidate = rideProvider.dispatchCandidate;

    if (quote == null && candidate == null) {
      return const SizedBox.shrink();
    }

    final baseFare = quote?.baseFare ?? 0.0;
    final distanceFare = quote?.distanceFare ?? 0.0;
    final timeFare = quote?.timeFare ?? 0.0;
    final demandMultiplier = quote?.demandMultiplier ?? 1.0;
    final subtotal = quote?.subtotal ?? 0.0;
    final total = quote?.total ?? 0.0;
    final currency = quote?.currency ?? 'PKR';
    final promoDiscount = (subtotal - total).clamp(0.0, double.infinity);
    final pickupEta = candidate?.pickupEtaMinutes ?? 0.0;
    final isChained = candidate?.isChainedFromDropoff ?? false;
    final handoffMinutes = candidate?.remainingDropoffMinutes ?? 0.0;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long,
                    color: AppTheme.primaryGreen, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Fare Summary',
                  style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildFareRow('Base Fare', baseFare, currency),
            _buildFareRow('Distance', distanceFare, currency),
            _buildFareRow('Time / Traffic', timeFare, currency),
            if (demandMultiplier > 1.0)
              _buildFareRow(
                'Demand (${demandMultiplier.toStringAsFixed(1)}x)',
                (subtotal - baseFare - distanceFare - timeFare).clamp(
                  0.0,
                  double.infinity,
                ),
                currency,
              ),
            if (promoDiscount > 0)
              _buildFareRow(
                'Promo Discount',
                -promoDiscount,
                currency,
                isDiscount: true,
              ),
            const Divider(),
            _buildFareRow('Total', total, currency, isTotal: true),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.access_time,
                    color: AppTheme.textSecondary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pickup ETA: ~${pickupEta.toInt()} min',
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (isChained) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.primaryGreen.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.directions,
                      color: AppTheme.primaryGreen,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Completing nearby drop',
                            style: AppTheme.lightTheme.textTheme.bodyMedium
                                ?.copyWith(
                              color: AppTheme.primaryGreen,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Estimated handoff: ~${handoffMinutes.toInt()} min',
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              color:
                                  AppTheme.primaryGreen.withValues(alpha: 0.8),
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
      ),
    );
  }

  Widget _buildFareRow(
    String label,
    double amount,
    String currency, {
    bool isDiscount = false,
    bool isTotal = false,
  }) {
    final isNegative = amount < 0;
    final displayAmount = isNegative ? -amount : amount;
    final sign = isNegative ? '-' : '';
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
            '$sign$currency ${displayAmount.toStringAsFixed(0)}',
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

  Widget _buildRequestRideButton(RideProvider rideProvider) {
    final canRequest = rideProvider.pickupLocation != null &&
        rideProvider.dropLocation != null &&
        rideProvider.distanceKm > 0;
    final fare =
        rideProvider.calculateFare(promoCode: rideProvider.appliedPromoCode);

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: canRequest && !rideProvider.isLoading
            ? () => Navigator.pushNamed(context, AppRoutes.rideRequest)
            : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 4,
        ),
        child: rideProvider.isLoading
            ? const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    canRequest ? 'Request Ride' : 'Set Pickup & Drop Location',
                    style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (canRequest) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Estimated Fare: Rs. ${fare.toStringAsFixed(0)}',
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildHistoryTab() {
    return Scaffold(
      appBar: AppBar(title: const Text('Ride History')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history, size: 80, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              'No rides yet',
              style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your ride history will appear here',
              style: AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab() {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final user = auth.user;
        return Scaffold(
          appBar: AppBar(title: const Text('Profile')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primaryGreen,
                    radius: 28,
                    child: Text(
                      user?.name.isNotEmpty == true
                          ? user!.name[0].toUpperCase()
                          : 'U',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(
                    user?.name ?? 'User',
                    style: AppTheme.lightTheme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(user?.email ?? ''),
                ),
              ),
              const SizedBox(height: 16),
              _buildProfileOption(Icons.wallet, 'Wallet', AppRoutes.wallet),
              _buildProfileOption(
                  Icons.security, 'Safety Center', AppRoutes.safety),
              _buildProfileOption(Icons.people, 'Emergency Contacts',
                  AppRoutes.emergencyContacts),
              _buildProfileOption(
                  Icons.settings, 'Settings', AppRoutes.settings),
              _buildProfileOption(Icons.help, 'Support', AppRoutes.support),
              const SizedBox(height: 16),
              Consumer<AuthProvider>(
                builder: (context, auth, _) => OutlinedButton(
                  onPressed: auth.isLoading ? null : () => auth.logout(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.errorRed,
                    side: BorderSide(color: AppTheme.errorRed),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'Logout',
                    style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                      color: AppTheme.errorRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileOption(IconData icon, String title, String route) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: AppTheme.primaryGreen),
        title: Text(title, style: AppTheme.lightTheme.textTheme.titleMedium),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pushNamed(context, route),
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      onTap: (index) => setState(() => _selectedIndex = index),
      type: BottomNavigationBarType.fixed,
      selectedItemColor: AppTheme.primaryGreen,
      unselectedItemColor: AppTheme.textSecondary,
      elevation: 8,
      selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
        BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
        BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
      ],
    );
  }
}

class RideTypeInfo {
  final String type;
  final IconData icon;
  final int baseFare;
  final int perKm;
  final int minimum;
  final String time;
  final int seats;
  final Color color;

  RideTypeInfo({
    required this.type,
    required this.icon,
    required this.baseFare,
    required this.perKm,
    required this.minimum,
    required this.time,
    required this.seats,
    required this.color,
  });
}

class _SafeSection extends StatefulWidget {
  final String name;
  final Widget? Function() builder;

  const _SafeSection({required this.name, required this.builder});

  @override
  State<_SafeSection> createState() => _SafeSectionState();
}

class _SafeSectionState extends State<_SafeSection> {
  bool _hasError = false;
  Object? _error;

  Widget _buildFallback() {
    return Card(
      color: Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, color: Colors.red.shade700, size: 32),
            const SizedBox(height: 12),
            Text(
              '${widget.name} section unavailable',
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error.toString(),
                style: const TextStyle(color: Colors.red, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _hasError = false;
                    _error = null;
                  });
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryGreen,
                  side: const BorderSide(color: AppTheme.primaryGreen),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return _buildFallback();
    }
    try {
      final section = widget.builder();
      if (section == null) {
        setState(() {
          _hasError = true;
          _error = 'Section returned null';
        });
        return _buildFallback();
      }
      return section;
    } catch (e) {
      setState(() {
        _hasError = true;
        _error = e;
      });
      return _buildFallback();
    }
  }
}
