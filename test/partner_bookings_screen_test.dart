// The partner's bookings screen: requests with time left to answer, accept/decline, and the right
// action for each state. The repository is faked; nothing touches the network.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/core/routing/routes.dart';
import 'package:velix_partner/features/bookings/partner_bookings_screen.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

BookingModel booking(String id, BookingStatus status, {DateTime? partnerRespondBy, DateTime? paymentDueAt}) => BookingModel(
      id: id,
      carId: 'veh_1',
      carName: 'Nissan Juke 2023',
      carImage: '',
      userId: 'u1',
      userName: '',
      partnerId: 'p1',
      startDate: DateTime(2027, 9, 14, 10),
      endDate: DateTime(2027, 9, 15, 10),
      pickupLocation: 'Lekki',
      dropoffLocation: 'Lekki',
      totalPrice: 35475,
      subtotal: 30000,
      status: status,
      paymentMethod: 'Flutterwave',
      partnerRespondBy: partnerRespondBy,
      paymentDueAt: paymentDueAt,
    );

class FakeRepo implements IBookingRepository {
  final calls = <String>[];
  @override
  Future<BookingModel> confirmBooking(String id) async {
    calls.add('accept $id');
    return booking(id, BookingStatus.awaitingPayment);
  }

  @override
  Future<BookingModel> rejectBooking(String id, {String? reason}) async {
    calls.add('decline $id: $reason');
    return booking(id, BookingStatus.rejected);
  }

  @override
  Future<BookingModel> cancelBooking(String id, {String? reason}) async {
    calls.add('cancel $id');
    return booking(id, BookingStatus.cancelled);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Future<FakeRepo> pump(WidgetTester tester, List<BookingModel> bookings) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final repo = FakeRepo();
  final router = GoRouter(
    initialLocation: AppRoutes.partnerBookings,
    routes: [
      GoRoute(path: AppRoutes.partnerBookings, builder: (_, __) => const PartnerBookingsScreen()),
      for (final path in ['${AppRoutes.pickup}/:id', '${AppRoutes.carReturn}/:id', AppRoutes.partnerTripUpdates, AppRoutes.partnerHome])
        GoRoute(path: path, builder: (_, __) => Scaffold(body: Text('route $path'))),
    ],
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [
      partnerBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
      bookingRepoProvider.overrideWithValue(repo),
    ],
    child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return repo;
}

void main() {
  testWidgets('opens on Requests with the count, time left to answer, and what the partner receives', (tester) async {
    await pump(tester, [
      booking('b1', BookingStatus.awaitingPartner, partnerRespondBy: DateTime.now().add(const Duration(minutes: 95))),
      booking('b2', BookingStatus.confirmed),
    ]);
    expect(find.text('Requests (1)'), findsOneWidget);
    expect(find.textContaining('Answer within 1h 3'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('₦30,000'), findsOneWidget); // you receive
    expect(find.text('₦35,475'), findsOneWidget); // customer pays
    expect(find.text('Start pickup'), findsNothing); // the confirmed one is under Upcoming
  });

  testWidgets('accepting calls the server', (tester) async {
    final repo = await pump(tester, [
      booking('b1', BookingStatus.awaitingPartner, partnerRespondBy: DateTime.now().add(const Duration(minutes: 30))),
    ]);
    await tester.tap(find.text('Accept'));
    await tester.pump();
    expect(repo.calls, ['accept b1']);
    await tester.pump(const Duration(seconds: 6)); // let the toast close
  });

  testWidgets('declining asks for a reason and sends it', (tester) async {
    final repo = await pump(tester, [
      booking('b1', BookingStatus.awaitingPartner, partnerRespondBy: DateTime.now().add(const Duration(minutes: 30))),
    ]);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(find.text('Decline this request?'), findsOneWidget);
    await tester.tap(find.text('The car needs maintenance'));
    await tester.pump();
    await tester.tap(find.text('Decline request'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['decline b1: The car needs maintenance']);
    await tester.pump(const Duration(seconds: 6)); // let the toast close
  });

  testWidgets('once the answer time has run out, the buttons are disabled', (tester) async {
    final repo = await pump(tester, [
      booking('b1', BookingStatus.awaitingPartner, partnerRespondBy: DateTime.now().subtract(const Duration(seconds: 5))),
    ]);
    expect(find.text('The time to answer ran out.'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pump();
    expect(repo.calls, isEmpty);
  });

  testWidgets('awaiting payment shows the hold, and no pickup yet', (tester) async {
    await pump(tester, [
      booking('b1', BookingStatus.awaitingPayment, paymentDueAt: DateTime.now().add(const Duration(minutes: 12))),
    ]);
    await tester.tap(find.text('Awaiting payment'));
    await tester.pump();
    expect(find.textContaining('Waiting for the customer to pay'), findsOneWidget);
    expect(find.text('Start pickup'), findsNothing);
  });

  testWidgets('only a paid, confirmed booking can be handed over', (tester) async {
    await pump(tester, [booking('b2', BookingStatus.confirmed)]);
    // No requests waiting, so it opens on Upcoming.
    expect(find.text('Start pickup'), findsOneWidget);
    expect(find.text('Trip updates'), findsNothing);
    await tester.tap(find.text('Start pickup'));
    await tester.pumpAndSettle();
    expect(find.text('route ${AppRoutes.pickup}/:id'), findsOneWidget); // the pickup for this booking
  });

  testWidgets('past bookings say what happened', (tester) async {
    await pump(tester, [booking('b3', BookingStatus.expired), booking('b4', BookingStatus.rejected)]);
    await tester.ensureVisible(find.text('Past'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past'));
    await tester.pump();
    expect(find.textContaining('It expired'), findsOneWidget);
    expect(find.text('You declined this request.'), findsOneWidget);
  });
}
