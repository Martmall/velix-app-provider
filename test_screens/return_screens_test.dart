// The partner's return screens, one per step.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/features/bookings/partner_pickup_screen.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

import 'harness.dart';

const _angles = ['front', 'rear', 'left', 'right', 'interior', 'dashboard'];

PickupSession session(PickupStatus status, {int photos = 6, bool? agreed, bool cleared = false}) => PickupSession(
      id: 'rs1',
      bookingId: 'b1',
      isReturn: true,
      status: status,
      requiredPhotos: _angles,
      photos: [for (final a in _angles.take(photos)) PickupPhoto(angle: a, url: 'https://photos.velix.ng/$a.jpg')],
      checklistItems: const [
        ChecklistItem('body', 'Body and paint'),
        ChecklistItem('glass', 'Windscreen and windows'),
        ChecklistItem('lights', 'Lights and indicators'),
        ChecklistItem('tyres', 'Tyres and spare'),
        ChecklistItem('ac', 'Air conditioning'),
      ],
      inspection: status == PickupStatus.open
          ? null
          : const PickupInspection(
              odometerKm: 48690,
              fuelEighths: 5,
              checklist: {
                'body': ChecklistAnswer(ok: false, note: 'New dent on the rear door'),
                'glass': ChecklistAnswer(ok: true),
                'lights': ChecklistAnswer(ok: true),
                'tyres': ChecklistAnswer(ok: true),
                'ac': ChecklistAnswer(ok: true),
              },
            ),
      pickupOdometerKm: 48210,
      pickupFuelEighths: 8,
      comparison: status == PickupStatus.open
          ? null
          : const ReturnComparison(
              kmDriven: 480,
              fuelChangeEighths: -3,
              newIssues: [(key: 'body', label: 'Body and paint', note: 'New dent on the rear door')],
              lateMinutes: 0,
            ),
      acknowledgement: agreed == null
          ? null
          : ReturnAcknowledgement(agreed: agreed, note: agreed ? null : 'The dent was there at pickup.', name: 'Adaeze Okafor'),
      signedName: agreed == null ? null : 'Adaeze Okafor',
      clearedAt: cleared ? DateTime.now() : null,
    );

class ShotReturns implements IReturnRepository {
  ShotReturns(this.current, {this.canOpen = true});
  final PickupSession? current;
  final bool canOpen;
  @override
  Future<BookingPickup> forBooking(String bookingId) async => BookingPickup(session: current, canOpen: canOpen);
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  setUpAll(setUpShots);
  final booking = partnerBooking('cmwp47c5u000ef5kcc07lvxat', BookingStatus.active, 0);
  Widget screen() => PartnerPickupScreen(bookingId: booking.id, booking: booking, isReturn: true);
  List<Override> with_(PickupSession? s, {bool canOpen = true}) => [
        returnRepoProvider.overrideWithValue(ShotReturns(s, canOpen: canOpen)),
        unclearedReturnsProvider.overrideWith((ref) async => const <UnclearedReturn>[]),
      ];

  testWidgets('60-return-start', (tester) async {
    await shoot(tester, '60-return-start', screen, extra: with_(null));
  });
  testWidgets('61-return-inspection', (tester) async {
    await shoot(tester, '61-return-inspection', screen, extra: with_(session(PickupStatus.open)), interact: (t) async {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -640));
      await t.pump(const Duration(milliseconds: 300));
    });
  });
  testWidgets('62-return-waiting', (tester) async {
    await shoot(tester, '62-return-waiting', screen, extra: with_(session(PickupStatus.inspected)));
  });
  testWidgets('63-return-code-disputed', (tester) async {
    await shoot(tester, '63-return-code-disputed', screen, extra: with_(session(PickupStatus.signed, agreed: false)));
  });
  testWidgets('64-return-clear', (tester) async {
    await shoot(tester, '64-return-clear', screen, extra: with_(session(PickupStatus.completed, agreed: true)));
  });
  testWidgets('65-return-cleared', (tester) async {
    await shoot(tester, '65-return-cleared', screen, extra: with_(session(PickupStatus.completed, agreed: true, cleared: true)));
  });
}
