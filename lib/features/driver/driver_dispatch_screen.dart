/// Thin driver UI shell for dispatching and claiming a ride.
///
/// Renders [RideSessionController] snapshots (claim result, lease, phase) and
/// surfaces the 409 conflict banner via the shared [RideStatusBanner] when a
/// competing driver already holds the ride lock.
///
/// The shell is intentionally stateless and side-effect free: the claim
/// action is reported through [onClaimPressed] so the caller can decide how
/// to handle the result.
library;

import 'package:flutter/material.dart';
import 'package:safarride/core/ride_session_controller.dart';
import 'package:safarride/features/shared/ride_status_banner.dart';

/// Driver-facing dispatch screen.
class DriverDispatchScreen extends StatelessWidget {
  /// Creates a driver shell bound to [controller].
  const DriverDispatchScreen({
    super.key,
    required this.controller,
    this.onClaimPressed,
  });

  /// The controller whose snapshot this screen reflects.
  final RideSessionController controller;

  /// Invoked when the driver presses "Claim ride".
  final void Function()? onClaimPressed;

  Future<void> _handleClaimPressed(BuildContext context) async {
    await controller.claimRide(requestId: 'claim_${controller.rideId}');
    if (!context.mounted) return;
    onClaimPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Driver Dispatch'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RideStatusBanner(controller: controller),
              const SizedBox(height: 16),
              if (controller.isClaimed) ...[
                Text(
                  'Lease held: ${controller.lease!.driverId}',
                  style: textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Lease expires ${controller.lease!.expiresAt.toLocal()}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                Text(
                  'No active claim for this ride.',
                  style: textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: controller.isClaimed
                    ? null
                    : () => _handleClaimPressed(context),
                icon: const Icon(Icons.device_hub),
                label: const Text('Claim ride'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
