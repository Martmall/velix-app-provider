// Screenshot harness for the partner app redesign (same approach as velix-app-user/test_screens):
// real screens, brand fonts, realistic partner data from fake repositories, local photos for
// every network image. Not part of `flutter test`. Run:
//   flutter test test_screens --update-goldens [--dart-define=SHOTS=after]
// PNGs land in test_screens/shots/<set>/ (git-ignored).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/core/routing/app_shell.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

const shotSet = String.fromEnvironment('SHOTS', defaultValue: 'before');
const phone = Size(390, 844);

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> assets) async {
    final loader = FontLoader(name);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  const base = 'packages/velix_core/assets/fonts';
  await family('packages/velix_core/HankenGrotesk', [for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) '$base/HankenGrotesk-$w.ttf']);
  await family('packages/velix_core/RedHatMono', [for (final w in ['Medium', 'SemiBold', 'Bold']) '$base/RedHatMono-$w.ttf']);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
  for (final path in ['/System/Library/Fonts/Supplemental/Arial Unicode.ttf', '/Library/Fonts/Arial Unicode.ttf']) {
    final f = File(path);
    if (f.existsSync()) {
      await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();
      break;
    }
  }
}

class _Photos extends HttpOverrides {
  _Photos(this.photos);
  final List<Uint8List> photos;
  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client(photos);
}

class _Client implements HttpClient {
  _Client(this.photos);
  final List<Uint8List> photos;
  @override
  bool autoUncompress = true;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request(photos[url.toString().hashCode.abs() % photos.length]);
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => getUrl(url);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.bytes);
  final Uint8List bytes;
  @override
  HttpHeaders get headers => _Headers();
  @override
  Future<HttpClientResponse> close() async => _Response(bytes);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.bytes);
  final Uint8List bytes;
  @override
  int get statusCode => 200;
  @override
  int get contentLength => bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(bytes).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> setUpShots() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _loadFonts();
  final photos = <Uint8List>[];
  for (final name in ['lexus_suv', 'mercedes_luxury', 'range_rover_sunset', 'tesla_electric']) {
    final f = File('../velix-app-user/assets/images/$name.jpg');
    if (f.existsSync()) photos.add(f.readAsBytesSync());
  }
  HttpOverrides.global = _Photos(photos);
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
}

// ---------------------------------------------------------------------------------------------
// Data

final partnerUser = UserModel(
  id: 'u_partner',
  fullName: 'Tunde Bakare',
  email: 'tunde@lekkiprestige.example',
  phone: '+234 802 555 0177',
  role: UserRole.partner,
  isVerified: true,
  businessName: 'Lekki Prestige Motors',
  bankName: 'GTBank',
  accountNumber: '0123456789',
  accountName: 'Lekki Prestige Motors Ltd',
  providerStatus: 'ACTIVE',
);

CarModel fleetCar(String id, String name, String category, double rate, {bool available = true, int year = 2023}) => CarModel(
      id: id,
      name: name,
      brand: name.split(' ').first,
      category: category,
      pricePerDay: rate,
      rating: 4.8,
      reviewsCount: 14,
      imageUrl: 'https://photos.velix.test/$id.jpg',
      transmission: 'Automatic',
      fuelType: 'Petrol',
      seats: 5,
      partnerId: 'p1',
      partnerName: 'Lekki Prestige Motors',
      partnerAvatar: '',
      location: 'Lekki Phase 1, Lagos',
      isAvailable: available,
      year: year,
      licensePlate: 'LSD-${id.hashCode.abs() % 900 + 100}-KJ',
    );

final fleet = [
  fleetCar('c1', 'Toyota Camry', 'Sedan', 45000),
  fleetCar('c2', 'Lexus RX 350', 'SUV', 85000),
  fleetCar('c3', 'Honda Accord', 'Sedan', 40000, available: false, year: 2022),
];

BookingModel partnerBooking(String id, BookingStatus status, int inDays, {int car = 1, String customer = 'Adaeze Okafor', DateTime? respondBy}) {
  final c = fleet[car];
  final start = DateTime.now().add(Duration(days: inDays));
  return BookingModel(
    id: id,
    carId: c.id,
    carName: '${c.name} ${c.year}',
    carImage: c.imageUrl,
    userId: 'u_$id',
    userName: customer,
    partnerId: 'p1',
    startDate: DateTime(start.year, start.month, start.day, 10),
    endDate: DateTime(start.year, start.month, start.day + 2, 10),
    pickupLocation: c.location,
    dropoffLocation: c.location,
    totalPrice: c.pricePerDay * 2 * 1.16,
    status: status,
    paymentMethod: 'Flutterwave',
    subtotal: c.pricePerDay * 2,
    fee: c.pricePerDay * 2 * 0.08,
    tax: c.pricePerDay * 2 * 0.08,
    dailyRate: c.pricePerDay,
    partnerRespondBy: respondBy,
  );
}

final partnerBookings = [
  partnerBooking('cmwq1aa0001', BookingStatus.awaitingPartner, 4, customer: 'Chidi Eze', respondBy: DateTime.now().add(const Duration(minutes: 84))),
  partnerBooking('cmwq1aa0002', BookingStatus.confirmed, 1, car: 0),
  partnerBooking('cmwq1aa0003', BookingStatus.active, -1, car: 1, customer: 'Ngozi Adeyemi'),
  partnerBooking('cmwq1aa0004', BookingStatus.completed, -9, car: 0, customer: 'Musa Ibrahim'),
];

final payouts = [
  WalletTransactionModel(id: 'w1', title: 'Scheduled payout', amount: 240000, isCredit: false, timestamp: DateTime.now().subtract(const Duration(days: 3)), reference: 'settlement_1', status: 'Completed'),
  WalletTransactionModel(id: 'w2', title: 'Withdrawal', amount: 50000, isCredit: false, timestamp: DateTime.now().subtract(const Duration(days: 12)), reference: 'wd_1', status: 'Completed'),
];

// ---------------------------------------------------------------------------------------------
// Fakes

class FakeAuth implements IAuthRepository {
  FakeAuth({this.signedIn = true});
  final bool signedIn;
  @override
  Future<UserModel?> getCurrentUser({bool refresh = false}) async => signedIn ? partnerUser : null;
  @override
  Future<VerificationStatus> getVerificationStatus({required bool asPartner}) async => VerificationStatus(status: 'ACTIVE');
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('FakeAuth.${invocation.memberName}');
}

class FakeFleet implements IFleetRepository {
  @override
  Future<List<CarModel>> getPartnerVehicles() async => fleet;
  @override
  Stream<List<CarModel>> streamPartnerVehicles() => Stream.value(fleet);
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('FakeFleet.${invocation.memberName}');
}

class FakeBookings implements IBookingRepository {
  @override
  Future<List<BookingModel>> getMyBookings() async => partnerBookings;
  @override
  Stream<List<BookingModel>> streamMyBookings() => Stream.value(partnerBookings);
  @override
  Future<BookingModel> getBookingById(String id) async => partnerBookings.firstWhere((b) => b.id == id);
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('FakeBookings.${invocation.memberName}');
}

class FakePayments implements IPaymentRepository {
  @override
  Future<WalletSummary> getWallet() async => WalletSummary(balance: 127600, currency: 'NGN');
  @override
  Future<List<WalletTransactionModel>> getWalletTransactions() async => payouts;
  @override
  Future<List<Bank>> listBanks() async => const [Bank(code: '044', name: 'Access Bank'), Bank(code: '058', name: 'Guaranty Trust Bank')];
  @override
  Future<BankDetails> resolveBankAccount({required String bankCode, required String accountNumber}) async =>
      BankDetails(bankName: 'Access Bank', bankCode: bankCode, accountNumber: accountNumber, accountName: 'LEKKI PRESTIGE MOTORS LTD');
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('FakePayments.${invocation.memberName}');
}

class FakeSupport implements ISupportRepository {
  @override
  Future<List<NotificationModel>> getNotifications() async => [
        NotificationModel(id: 'pn1', recipientId: 'u_partner', title: 'New booking request', message: 'Chidi Eze wants your Lexus RX 350 for 2 days. Answer within 2 hours.', timestamp: DateTime.now().subtract(const Duration(minutes: 6)), bookingId: 'cmwq1aa0001'),
        NotificationModel(id: 'pn2', recipientId: 'u_partner', title: 'Payout sent', message: "We've sent ₦240,000 to GTBank ••6789 (ref GTB-001).", timestamp: DateTime.now().subtract(const Duration(days: 3)), isRead: true),
      ];
  @override
  Future<List<DisputeModel>> getMyDisputes() async => [];
  @override
  Future<List<SupportTicketModel>> getMyTickets() async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('FakeSupport.${invocation.memberName}');
}

List<Override> fakeOverrides({bool signedIn = true}) => [
      authRepoProvider.overrideWithValue(FakeAuth(signedIn: signedIn)),
      fleetRepoProvider.overrideWithValue(FakeFleet()),
      bookingRepoProvider.overrideWithValue(FakeBookings()),
      paymentRepoProvider.overrideWithValue(FakePayments()),
      supportRepoProvider.overrideWithValue(FakeSupport()),
    ];

// ---------------------------------------------------------------------------------------------

Future<void> shoot(
  WidgetTester tester,
  String name,
  Widget Function() screen, {
  bool signedIn = true,
  ThemeMode mode = ThemeMode.light,
  Widget Function(Widget child)? wrap,
  int? tab,
  List<Override> extra = const [],
  Future<void> Function(WidgetTester tester)? interact,
}) async {
  final problems = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) => problems.add(details.exceptionAsString().split('\n').first);
  addTearDown(() {
    FlutterError.onError = previous;
    if (problems.isNotEmpty) debugPrint('[$name] ${problems.toSet().join(' | ')}');
  });
  tester.view.physicalSize = phone * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/__shot',
    routes: [
      GoRoute(
        path: '/__shot',
        builder: (_, __) => tab == null
            ? screen()
            : Scaffold(
                body: screen(),
                bottomNavigationBar: VelixNavBar(destinations: PartnerAppShell.destinations, selectedIndex: tab, onSelected: (_) {}),
              ),
      ),
      GoRoute(path: '/:rest(.*)', builder: (_, s) => Scaffold(body: Center(child: Text(s.uri.toString())))),
    ],
  );
  await tester.runAsync(() async {
    await tester.pumpWidget(ProviderScope(
      overrides: [...fakeOverrides(signedIn: signedIn), ...extra],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        routerConfig: router,
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));
    }
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element, onError: (_, __) {});
    }
    await tester.pump(const Duration(milliseconds: 300));
    if (interact != null) {
      await interact(tester);
      await tester.pump(const Duration(milliseconds: 300));
    }
  });
  final suffix = mode == ThemeMode.dark ? '-night' : '';
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$shotSet/$name$suffix.png'));
  // Stop screens that refresh on a timer.
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
}
