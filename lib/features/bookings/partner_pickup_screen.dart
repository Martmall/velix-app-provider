import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:velix_core/velix_core.dart';

import '../../core/routing/routes.dart';
import '../../providers/partner_app_providers.dart';

/// Opens the camera for handover photos (tests stand in for it). The same provider the shared
/// screen reads, so an override here reaches it.
final pickupCameraProvider = handoverCameraProvider;

/// The partner's side of the pickup and, with [isReturn], of the car return. The screen itself
/// lives in velix_core (HandoverScreen), shared with the driver app; this wrapper adds where Done
/// goes and which partner lists to refresh when the handover completes or the car is cleared.
class PartnerPickupScreen extends ConsumerWidget {
  final String bookingId;
  final BookingModel? booking;
  final bool isReturn;

  const PartnerPickupScreen({super.key, required this.bookingId, this.booking, this.isReturn = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HandoverScreen(
        bookingId: bookingId,
        booking: booking,
        isReturn: isReturn,
        exitRoute: AppRoutes.partnerBookings,
        onChanged: () {
          ref.invalidate(partnerBookingsProvider);
          ref.invalidate(unclearedReturnsProvider);
        },
      );
}
