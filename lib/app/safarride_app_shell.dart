/// Role-switchable app shell wiring the two ride screens.
///
/// The shell is intentionally thin: it receives an injected
/// [RideSessionController] and callbacks, then renders [PassengerRideScreen]
/// or [DriverDispatchScreen] according to [role], forwarding the controller
/// and callbacks so the host owns navigation and side effects.
///
/// No endpoints, credentials, or secrets are embedded here.
library;

import 'package:flutter/material.dart';
import 'package:safarride/core/ride_session_controller.dart';
import 'package:safarride/features/driver/driver_dispatch_screen.dart';
import 'package:safarride/features/passenger/passenger_ride_screen.dart';
import 'package:safarride/security/trust_guard.dart';

/// The active user role rendered by the shell.
enum AppShellRole {
  passenger,
  driver,
}

/// Callbacks reported by the shell's ride screens.
///
/// The host decides how to deliver each action (navigation, API calls,
/// analytics, ...); the shell only reports user intent.
class SafarrideAppShellCallbacks {
  const SafarrideAppShellCallbacks({
    this.onRoleSwitch,
    this.onClaimPressed,
    this.onSosTriggered,
    this.onLiveTripShared,
  });

  /// Invoked when the user asks to switch roles (passenger <-> driver).
  final VoidCallback? onRoleSwitch;

  /// Invoked when the driver presses "Claim ride".
  final VoidCallback? onClaimPressed;

  /// Invoked with the built [SosAlertPayload] when the rider triggers SOS.
  final void Function(SosAlertPayload payload)? onSosTriggered;

  /// Invoked with the built [LiveTripSharePayload] when the rider shares the
  /// live trip.
  final void Function(LiveTripSharePayload payload)? onLiveTripShared;
}

/// Thin role-switchable shell for the ride-hailing UI.
class SafarrideAppShell extends StatelessWidget {
  /// Creates a shell bound to [controller] and [role].
  const SafarrideAppShell({
    super.key,
    required this.controller,
    required this.role,
    this.callbacks,
  });

  /// The ride session controller whose snapshots the screens reflect.
  final RideSessionController controller;

  /// Role determining which screen is rendered.
  final AppShellRole role;

  /// Optional callbacks forwarded to the rendered screen.
  final SafarrideAppShellCallbacks? callbacks;

  bool get _isDriver => role == AppShellRole.driver;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isDriver ? 'Driver Dispatch' : 'Passenger Ride'),
        automaticallyImplyLeading: false,
        actions: <Widget>[
          if (callbacks?.onRoleSwitch != null)
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Switch role',
              onPressed: callbacks!.onRoleSwitch,
            ),
        ],
      ),
      body: _isDriver
          ? DriverDispatchScreen(
              controller: controller,
              onClaimPressed: callbacks?.onClaimPressed,
            )
          : PassengerRideScreen(
              controller: controller,
              onSosTriggered: callbacks?.onSosTriggered,
              onLiveTripShared: callbacks?.onLiveTripShared,
            ),
    );
  }
}
