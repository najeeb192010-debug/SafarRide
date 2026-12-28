/// A thin, read-only banner that renders a [RideSessionController] snapshot.
///
/// Shows:
///   * an idle state when no ride has been claimed,
///   * the active ride phase/state while a ride is in progress,
///   * a 409 conflict banner when the last claim was rejected because the
///     ride is already locked by another driver
///     ([dispatch.ClaimOutcome.conflictAlreadyLocked]).
///
/// The shell introduces no business logic and no side effects: it only
/// reflects snapshot getters so it can be placed above any ride screen for
/// both passengers and drivers.
library;

import 'package:flutter/material.dart';
import 'package:safarride/core/ride_session_controller.dart';
import 'package:safarride/dispatch/matching_service.dart' as dispatch;

/// Banner that reflects the current [RideSessionController] snapshot.
class RideStatusBanner extends StatelessWidget {
  /// Creates a banner bound to [controller].
  const RideStatusBanner({
    super.key,
    required this.controller,
  });

  /// The controller whose snapshot this banner reflects.
  final RideSessionController controller;

  /// True when the last claim result is a 409 conflict (ride already locked).
  bool get _isConflict =>
      controller.lastClaim != null &&
      controller.lastClaim!.outcome ==
          dispatch.ClaimOutcome.conflictAlreadyLocked;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (_isConflict) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.error.withValues(alpha: 0.1),
          border: Border.all(color: colorScheme.error),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '409 Conflict — ride already claimed',
                    style: textTheme.titleMedium?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Locked by ${controller.lastClaim!.lockedDriverId ?? 'another driver'}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.error.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (controller.isClaimed) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.1),
          border: Border.all(color: colorScheme.primary),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.directions_car, color: Colors.green, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Active ride — ${controller.phase.name}',
                    style: textTheme.titleMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'State: ${controller.rideState.name}${controller.lease != null ? ' · lease ${controller.lease!.driverId}' : ''}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, color: Colors.grey, size: 20),
          const SizedBox(width: 8),
          Text(
            'Ride session idle — no active ride',
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
