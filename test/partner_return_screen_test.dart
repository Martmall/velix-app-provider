// The partner's return: start, photograph, inspect (mileage can't go below pickup), wait for the
// customer to confirm or disagree, type their code, then clear the car. The repository is a fake
// that moves the session the way the server does (velix-web return.service.ts).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/features/bookings/partner_pickup_screen.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

const items = [ChecklistItem('body', 'Body and paint'), ChecklistItem('tyres', 'Tyres')];

class FakeReturns implements IReturnRepository {
  PickupSession? session;
  bool canOpen = true;
  final calls = <String>[];
  String? clearNotes;

  PickupSession _with(PickupStatus status,
          {List<PickupPhoto>? photos, PickupInspection? inspection, ReturnAcknowledgement? ack, DateTime? clearedAt}) =>
      PickupSession(
        id: 'rs1',
        bookingId: 'b1',
        isReturn: true,
        status: status,
        requiredPhotos: const ['front', 'rear'],
        photos: photos ?? session?.photos ?? const [],
        checklistItems: items,
        inspection: inspection ?? session?.inspection,
        pickupOdometerKm: 48210,
        pickupFuelEighths: 8,
        comparison: (inspection ?? session?.inspection) == null
            ? null
            : const ReturnComparison(kmDriven: 480, fuelChangeEighths: -4, newIssues: [], lateMinutes: 0),
        acknowledgement: ack ?? session?.acknowledgement,
        signedName: status.index >= PickupStatus.signed.index ? 'Ada Obi' : null,
        clearedAt: clearedAt,
      );

  void customerAnswers({required bool agree}) => session = _with(PickupStatus.signed,
      ack: ReturnAcknowledgement(agreed: agree, note: agree ? null : 'The dent was there at pickup.'));

  @override
  Future<BookingPickup> forBooking(String bookingId) async => BookingPickup(session: session, canOpen: canOpen);

  @override
  Future<PickupSession> open(String bookingId) async {
    calls.add('open');
    return session = _with(PickupStatus.open, photos: const []);
  }

  @override
  Future<PickupSession> uploadPhoto(String sessionId, {required String angle, required String path, required DateTime capturedAt}) async {
    calls.add('photo $angle');
    return session = _with(PickupStatus.open, photos: [...session!.photos, PickupPhoto(angle: angle, capturedAt: capturedAt)]);
  }

  @override
  Future<PickupSession> saveInspection(String sessionId,
      {required int odometerKm, required int fuelEighths, required Map<String, ChecklistAnswer> checklist, String? conditionNotes}) async {
    calls.add('inspect $odometerKm');
    return session = _with(PickupStatus.inspected,
        inspection: PickupInspection(odometerKm: odometerKm, fuelEighths: fuelEighths, checklist: checklist));
  }

  @override
  Future<PickupSession> complete(String sessionId, String code) async {
    if (code != '731205') throw ApiException('That code isn\'t right. 4 tries left.', statusCode: 422);
    calls.add('complete');
    return session = _with(PickupStatus.completed);
  }

  @override
  Future<PickupSession> clear(String sessionId, {String? notes}) async {
    calls.add('clear');
    clearNotes = notes;
    return session = _with(PickupStatus.completed, clearedAt: DateTime.now());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<FakeReturns> pump(WidgetTester tester, FakeReturns repo) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      returnRepoProvider.overrideWithValue(repo),
      pickupCameraProvider.overrideWithValue(() async => '/tmp/shot.jpg'),
      partnerBookingsProvider.overrideWith((ref) => Stream.value(const <BookingModel>[])),
      unclearedReturnsProvider.overrideWith((ref) async => const <UnclearedReturn>[]),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: const PartnerPickupScreen(bookingId: 'b1', isReturn: true)),
  ));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox()); // stops the screen's refresh timer
  await tester.pump(const Duration(seconds: 6)); // lets any toast close
}

Finder field(String label) => find.descendant(of: find.widgetWithText(VelixField, label), matching: find.byType(TextField));

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('start, photos, and an inspection that can\'t go below the pickup mileage', (tester) async {
    final repo = await pump(tester, FakeReturns());
    expect(find.textContaining('brings the car back'), findsOneWidget);

    await tap(tester, find.text('Start return'));
    await tap(tester, find.text('Front'));
    await tap(tester, find.text('Back'));
    expect(repo.calls, ['open', 'photo front', 'photo rear']);
    expect(find.text('At pickup: 48,210 km'), findsOneWidget);

    await tester.enterText(field('Mileage (km)'), '48000');
    await tap(tester, find.text('Half'));
    await tap(tester, find.text('Save inspection'));
    expect(repo.calls.where((c) => c.startsWith('inspect')), isEmpty);
    expect(find.textContaining('lower than at pickup'), findsOneWidget);

    await tester.enterText(field('Mileage (km)'), '48690');
    await tap(tester, find.text('Save inspection'));
    expect(repo.calls.last, 'inspect 48690');
    expect(find.textContaining('to confirm'), findsOneWidget);
    expect(find.text('480 km'), findsOneWidget); // the comparison
    await unmount(tester);
  });

  testWidgets('a disagreement is shown; the code closes the rental; then the car is cleared', (tester) async {
    final repo = FakeReturns();
    await pump(tester, repo);
    await tap(tester, find.text('Start return'));
    repo.customerAnswers(agree: false);
    // Pull to refresh picks up the customer's answer.
    await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Ada Obi disagreed'), findsOneWidget);
    expect(find.textContaining('The dent was there at pickup.'), findsOneWidget);
    expect(find.text('Return code'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, '731205');
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'complete');
    expect(find.textContaining('Clear it when it'), findsOneWidget);
    expect(find.text('Done'), findsNothing);

    await tester.enterText(field('Clearance notes (optional)'), 'Washed and refuelled');
    await tap(tester, find.text('Clear the car'));
    expect(repo.calls.last, 'clear');
    expect(repo.clearNotes, 'Washed and refuelled');
    expect(find.text('Car cleared'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a car not out on a trip can\'t be returned', (tester) async {
    await pump(tester, FakeReturns()..canOpen = false);
    expect(find.textContaining('isn\'t out on a trip'), findsOneWidget);
    final button = tester.widget<VelixDockButton>(find.byType(VelixDockButton));
    expect(button.onPressed, isNull);
    await unmount(tester);
  });
}
