// The pickup check: the partner enters the customer's booking number (BK- + 6 characters),
// pasted whole or typed, in any case, with or without "BK-".
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/core/routing/routes.dart';
import 'package:velix_partner/features/bookings/verify_pickup2_screen.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

const bookingId = 'cmwp47c5u000ef5kcc07lvxat'; // number BK-7LVXAT

BookingModel confirmed() => BookingModel(
      id: bookingId,
      carId: 'veh_1',
      carName: 'Nissan Juke 2023',
      carImage: 'x',
      userId: 'u1',
      userName: '',
      partnerId: 'p1',
      startDate: DateTime(2027, 9, 14, 10),
      endDate: DateTime(2027, 9, 15, 10),
      pickupLocation: 'Lekki',
      dropoffLocation: 'Lekki',
      totalPrice: 35475,
      status: BookingStatus.confirmed,
      paymentMethod: 'Flutterwave',
    );

class FakeRepo implements IBookingRepository {
  final started = <String>[];
  @override
  Future<BookingModel> startRental(String id) async {
    started.add(id);
    return confirmed().copyWith(status: BookingStatus.active);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('referenceMatches', () {
    for (final input in ['BK-7LVXAT', 'bk-7lvxat', '7LVXAT', '7lvxat', ' BK 7LV XAT ', 'BK7LVXAT']) {
      test('accepts "$input"', () => expect(referenceMatches(input, bookingId), isTrue));
    }
    for (final input in ['', 'B', 'BK-', 'BK-7LVXA', 'BK-7LVXAX', '07LVXAT']) {
      test('refuses "$input"', () => expect(referenceMatches(input, bookingId), isFalse));
    }
  });

  testWidgets('a pasted "BK-7LVXAT" goes in whole and hands the car over', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final repo = FakeRepo();
    final router = GoRouter(
      initialLocation: AppRoutes.verifyPickup2,
      routes: [
        GoRoute(path: AppRoutes.verifyPickup2, builder: (_, __) => VerifyPickup2Screen(booking: confirmed())),
        GoRoute(path: AppRoutes.partnerTripUpdates, builder: (_, __) => const Scaffold(body: Text('trip updates'))),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        bookingRepoProvider.overrideWithValue(repo),
        partnerBookingsProvider.overrideWith((ref) => Stream.value([confirmed()])),
      ],
      child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
    ));
    await tester.pump();

    // The clipboard holds what the customer app copies.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': 'BK-7LVXAT'};
      return null;
    });
    await tester.tap(find.byTooltip('Paste'));
    await tester.pump();
    expect(find.text('BK-7LVXAT'), findsWidgets); // the whole number, not just "B"

    await tester.ensureVisible(find.text('Hand over the car'));
    await tester.tap(find.text('Hand over the car'));
    await tester.pumpAndSettle();
    expect(repo.started, [bookingId]);
    await tester.pump(const Duration(seconds: 6)); // let the toast close
  });

  testWidgets('typing it with a long-press paste also works (the field takes any length)', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [partnerBookingsProvider.overrideWith((ref) => Stream.value([confirmed()]))],
      child: MaterialApp(theme: AppTheme.lightTheme, home: VerifyPickup2Screen(booking: confirmed())),
    ));
    await tester.enterText(find.byType(TextField), 'bk-7lvxat');
    await tester.pump();
    expect(find.text('BK-7LVXAT'), findsWidgets); // upper-cased, nothing dropped
  });
}
