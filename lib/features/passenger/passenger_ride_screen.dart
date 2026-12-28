/// Thin passenger UI shell that renders [RideSessionController] snapshots.
///
/// The shell is intentionally stateless and side-effect free: it reads the
/// controller's snapshot getters (ride state, claim result, last SOS payload)
/// and reports user actions (SOS / live trip share) through callbacks so the
/// caller decides how to deliver them.
library;

import 'package:flutter/material.dart';
import 'package:safarride/core/ride_session_controller.dart';
import 'package:safarride/features/shared/ride_status_banner.dart';
import 'package:safarride/security/trust_guard.dart';

/// Passenger-facing ride screen.
class PassengerRideScreen extends StatelessWidget {
  /// Creates a passenger shell bound to [controller].
  const PassengerRideScreen({
    super.key,
    required this.controller,
    this.onSosTriggered,
    this.onLiveTripShared,
  });

  /// The controller whose snapshot this screen reflects.
  final RideSessionController controller;

  /// Invoked with the built [SosAlertPayload] when the rider triggers SOS.
  final void Function(SosAlertPayload payload)? onSosTriggered;

  /// Invoked with the built [LiveTripSharePayload] when the rider shares the
  /// live trip.
  final void Function(LiveTripSharePayload payload)? onLiveTripShared;

  Future<void> _handleSosPressed(BuildContext context) async {
    final payload = await controller.buildSosPayload(
      alertId: 'sos_${controller.rideId}',
      triggeredByUserId: controller.riderId,
      role: 'rider',
      location: <String, double>{
        'latitude': 24.8607,
        'longitude': 67.0011,
      },
      triggeredAt: DateTime.now(),
      emergencyContacts: const <String>[],
      vehicleSummary: <String, dynamic>{
        'tier': 'Economy',
        'plate': 'LEA-456',
      },
      rideStatus: controller.rideState.name,
      note: 'Rider-initiated SOS',
    );
    if (!context.mounted) return;
    onSosTriggered?.call(payload);
  }

  void _handleSharePressed(BuildContext context) {
    final payload = controller.buildLiveTripSharePayload(
      shareToken: 'share_${controller.rideId}',
      driverId: controller.driverId,
      currentLocation: <String, double>{
        'latitude': 24.8607,
        'longitude': 67.0011,
      },
      destinationLabel: 'Drop-off',
      etaMinutes: 12,
      expiresAt: DateTime.now().add(const Duration(minutes: 30)),
      isReadOnly: true,
    );
    if (!context.mounted) return;
    onLiveTripShared?.call(payload);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Passenger Ride'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RideStatusBanner(controller: controller),
              const SizedBox(height: 16),
              Text(
                'Ride state: ${controller.rideState.name}',
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (controller.lastSosPayload != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Last SOS alert',
                        style: textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${controller.lastSosPayload!.alertId} (${controller.lastSosPayload!.role})',
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => _handleSosPressed(context),
                icon: const Icon(Icons.emergency),
                label: const Text('Trigger SOS'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _handleSharePressed(context),
                icon: const Icon(Icons.share),
                label: const Text('Share live trip'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
