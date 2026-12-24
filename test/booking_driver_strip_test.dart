// Sending a driver from a booking, seeing where they are, and taking them off.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/features/bookings/booking_driver_strip.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

BookingModel booking(BookingStatus status, {String? driverId}) => BookingModel(
      id: 'cmwp47c5u000ef5kcc07lvxat',
      carId: 'veh_1',
      carName: 'Lexus RX 350',
      carImage: '',
      userId: 'u1',
      userName: '',
      partnerId: 'p1',
      startDate: DateTime(2027, 9, 14, 10),
      endDate: DateTime(2027, 9, 15, 10),
      pickupLocation: 'Lekki',
      dropoffLocation: 'Lekki',
      totalPrice: 35475,
      status: status,
      paymentMethod: 'Flutterwave',
      driverId: driverId,
    );

DriverTask task(String kind, String status) => DriverTask.fromJson({
      'id': 'dt_$kind',
      'kind': kind,
      'status': status,
      'dueAt': '2027-09-14T10:00:00.000Z',
      'driver': {'id': 'drv_1', 'firstName': 'Tunde', 'lastName': 'Bello'},
      'booking': {'id': 'cmwp47c5u000ef5kcc07lvxat', 'status': 'CONFIRMED', 'vehicle': {'title': 'Lexus RX 350'}},
    });

class FakeDrivers implements IDriverRepository {
  final calls = <String>[];
  List<DriverTask> jobs = [];

  @override
  Future<List<PartnerDriver>> partnerDrivers() async => const [
        PartnerDriver(id: 'drv_1', firstName: 'Tunde', lastName: 'Bello', hasAccount: true),
        PartnerDriver(id: 'drv_2', firstName: 'Emeka', lastName: 'Okafor'),
      ];
  @override
  Future<List<DriverTask>> assign(String bookingId, String driverId) async {
    calls.add('assign $bookingId $driverId');
    return jobs;
  }

  @override
  Future<List<DriverTask>> forBooking(String bookingId) async => jobs;
  @override
  Future<List<DriverTask>> unassign(String bookingId, {String? reason}) async {
    calls.add('unassign $bookingId');
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<void> pump(WidgetTester tester, BookingModel b, FakeDrivers drivers) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      driverRepoProvider.overrideWithValue(drivers),
      partnerBookingsProvider.overrideWith((ref) => Stream.value(const [])),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: BookingDriverStrip(booking: b)))),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no driver yet: choose one from your drivers and they get the job', (tester) async {
    final drivers = FakeDrivers();
    await pump(tester, booking(BookingStatus.confirmed), drivers);
    await tester.tap(find.text('Send a driver'));
    await tester.pumpAndSettle();
    expect(find.text('Has the driver app'), findsOneWidget);
    expect(find.text("Hasn't set up the driver app yet"), findsOneWidget);
    await tester.tap(find.text('Tunde Bello'));
    await tester.pumpAndSettle();
    expect(drivers.calls, ['assign cmwp47c5u000ef5kcc07lvxat drv_1']);
    expect(find.textContaining('has the job in the Velix Driver app'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('on a trip the button is for the return', (tester) async {
    await pump(tester, booking(BookingStatus.active), FakeDrivers());
    expect(find.text('Send a driver for the return'), findsOneWidget);
  });

  testWidgets("with a driver: where they are on this handover, and they can be taken off", (tester) async {
    final drivers = FakeDrivers()..jobs = [task('PICKUP', 'ON_THE_WAY'), task('RETURN', 'ASSIGNED')];
    await pump(tester, booking(BookingStatus.confirmed, driverId: 'drv_1'), drivers);
    expect(find.text('Tunde Bello · Pickup: On the way'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Take Tunde Bello off this booking?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Remove').last);
    await tester.pumpAndSettle();
    expect(drivers.calls, ['unassign cmwp47c5u000ef5kcc07lvxat']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('during the trip it shows the return task', (tester) async {
    final drivers = FakeDrivers()..jobs = [task('PICKUP', 'DONE'), task('RETURN', 'ACCEPTED')];
    await pump(tester, booking(BookingStatus.active, driverId: 'drv_1'), drivers);
    expect(find.text('Tunde Bello · Return: Accepted'), findsOneWidget);
  });
}
