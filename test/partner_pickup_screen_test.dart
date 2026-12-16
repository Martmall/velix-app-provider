// The partner's pickup: start, photograph every angle, inspect, wait for the signature, and
// type the customer's code. The repository is a fake that moves the session the way the server
// does (velix-web pickup.service.ts), so this checks the screen asks for the right steps.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/features/bookings/partner_pickup_screen.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

const items = [ChecklistItem('body', 'Body and paint'), ChecklistItem('tyres', 'Tyres')];

class FakePickups implements IPickupRepository {
  PickupSession? session;
  bool canOpen = true;
  final calls = <String>[];
  Map<String, ChecklistAnswer>? checklist;
  int? fuel;
  String? lastCode;

  PickupSession _with(PickupStatus status, {List<PickupPhoto>? photos, PickupInspection? inspection}) => PickupSession(
        id: 'ps1',
        bookingId: 'b1',
        status: status,
        requiredPhotos: const ['front', 'rear'],
        photos: photos ?? session?.photos ?? const [],
        checklistItems: items,
        inspection: inspection ?? session?.inspection,
        signedName: status == PickupStatus.signed || status == PickupStatus.completed ? 'Ada Obi' : null,
      );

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
    this.checklist = checklist;
    fuel = fuelEighths;
    return session = _with(PickupStatus.inspected,
        inspection: PickupInspection(odometerKm: odometerKm, fuelEighths: fuelEighths, checklist: checklist, conditionNotes: conditionNotes));
  }

  @override
  Future<PickupSession> complete(String sessionId, String code) async {
    lastCode = code;
    if (code != '482913') throw ApiException('That code is wrong. 4 tries left.', statusCode: 422);
    calls.add('complete');
    return session = _with(PickupStatus.completed);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<FakePickups> pump(WidgetTester tester, FakePickups repo) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      pickupRepoProvider.overrideWithValue(repo),
      pickupCameraProvider.overrideWithValue(() async => '/tmp/shot.jpg'),
      partnerBookingsProvider.overrideWith((ref) => Stream.value(const <BookingModel>[])),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: const PartnerPickupScreen(bookingId: 'b1')),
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
  testWidgets('start, photos, then the inspection with a problem noted', (tester) async {
    final repo = await pump(tester, FakePickups());
    expect(find.textContaining('Ready when you meet'), findsOneWidget);

    await tap(tester, find.text('Start pickup'));
    expect(repo.calls, ['open']);
    expect(find.text('Photograph the car'), findsOneWidget);
    expect(find.text('Save inspection'), findsNothing); // not until every photo is in

    await tap(tester, find.text('Front'));
    await tap(tester, find.text('Back'));
    expect(repo.calls, ['open', 'photo front', 'photo rear']);
    expect(find.text('Photos done'), findsOneWidget);

    // Saving without the mileage says what's missing and sends nothing.
    await tap(tester, find.text('Save inspection'));
    expect(repo.calls.where((c) => c.startsWith('inspect')), isEmpty);

    await tester.enterText(field('Mileage (km)'), '48210');
    await tap(tester, find.text('Half'));
    // A problem needs a note before it can be saved.
    await tap(tester, find.text('Problem').last);
    await tap(tester, find.text('Save inspection'));
    expect(repo.calls.where((c) => c.startsWith('inspect')), isEmpty);
    await tester.enterText(field("What's wrong?"), 'Front left tyre worn');
    await tap(tester, find.text('Save inspection'));

    expect(repo.calls.last, 'inspect 48210');
    expect(repo.fuel, 4);
    expect(repo.checklist!['body']!.ok, isTrue);
    expect(repo.checklist!['tyres']!.ok, isFalse);
    expect(repo.checklist!['tyres']!.toJson(), {'ok': false, 'note': 'Front left tyre worn'});
    expect(find.textContaining('to sign'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a wrong code is refused and cleared; the right one hands the car over', (tester) async {
    final repo = FakePickups();
    repo.session = repo._with(PickupStatus.signed,
        inspection: const PickupInspection(odometerKm: 48210, fuelEighths: 4, checklist: {}));
    await pump(tester, repo);
    expect(find.text('Ada Obi has signed'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '111111');
    await tester.pumpAndSettle();
    expect(repo.lastCode, '111111');
    expect(repo.calls, isEmpty);
    expect(find.textContaining('4 tries left'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '482913');
    await tester.pumpAndSettle();
    expect(repo.calls, ['complete']);
    expect(find.text('Car handed over'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('before the pickup window, Start is off and says why', (tester) async {
    final repo = await pump(tester, FakePickups()..canOpen = false);
    expect(find.text('Not time yet'), findsOneWidget);
    await tap(tester, find.text('Start pickup'));
    expect(repo.calls, isEmpty);
    await unmount(tester);
  });
}
