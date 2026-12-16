// The partner's pickup screens, one per step.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/features/bookings/partner_pickup_screen.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

import 'harness.dart';

const _angles = ['front', 'rear', 'left', 'right', 'interior', 'dashboard'];

PickupSession session(PickupStatus status, {int photos = 6, DateTime? lockedUntil}) => PickupSession(
      id: 'ps1',
      bookingId: 'b1',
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
              odometerKm: 48210,
              fuelEighths: 6,
              checklist: {
                'body': ChecklistAnswer(ok: true),
                'glass': ChecklistAnswer(ok: true),
                'lights': ChecklistAnswer(ok: true),
                'tyres': ChecklistAnswer(ok: false, note: 'Front left tyre worn, still legal'),
                'ac': ChecklistAnswer(ok: true),
              },
            ),
      signedName: status == PickupStatus.signed || status == PickupStatus.completed ? 'Adaeze Okafor' : null,
      codeLockedUntil: lockedUntil,
    );

class ShotPickups implements IPickupRepository {
  ShotPickups(this.current, {this.canOpen = true});
  final PickupSession? current;
  final bool canOpen;
  @override
  Future<BookingPickup> forBooking(String bookingId) async => BookingPickup(session: current, canOpen: canOpen);
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  setUpAll(setUpShots);
  final booking = partnerBooking('cmwp47c5u000ef5kcc07lvxat', BookingStatus.confirmed, 0);
  Widget screen() => PartnerPickupScreen(bookingId: booking.id, booking: booking);
  List<Override> with_(PickupSession? s, {bool canOpen = true}) =>
      [pickupRepoProvider.overrideWithValue(ShotPickups(s, canOpen: canOpen))];

  testWidgets('50-pickup-start', (tester) async {
    await shoot(tester, '50-pickup-start', screen, extra: with_(null));
  });
  testWidgets('51-pickup-photos', (tester) async {
    await shoot(tester, '51-pickup-photos', screen, extra: with_(session(PickupStatus.open, photos: 3)));
  });
  testWidgets('52-pickup-inspection', (tester) async {
    await shoot(tester, '52-pickup-inspection', screen, extra: with_(session(PickupStatus.open)), interact: (t) async {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -640));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Half'));
      await t.tap(find.text('Problem').at(3));
      await t.pump(const Duration(milliseconds: 300));
    });
  });
  testWidgets('53-pickup-waiting', (tester) async {
    await shoot(tester, '53-pickup-waiting', screen, extra: with_(session(PickupStatus.inspected)));
  });
  testWidgets('54-pickup-code', (tester) async {
    await shoot(tester, '54-pickup-code', screen, extra: with_(session(PickupStatus.signed)));
  });
  testWidgets('55-pickup-locked', (tester) async {
    await shoot(tester, '55-pickup-locked', screen,
        extra: with_(session(PickupStatus.signed, lockedUntil: DateTime.now().add(const Duration(minutes: 14)))));
  });
  testWidgets('56-pickup-done', (tester) async {
    await shoot(tester, '56-pickup-done', screen, extra: with_(session(PickupStatus.completed)));
  });
}
