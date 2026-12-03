// The phone's Back button in the partner app, through the app's real router: back a screen,
// other tabs return to Home, and only a second Back on Home closes the app.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/core/routing/app_router.dart';
import 'package:velix_partner/core/routing/routes.dart';

import '../test_screens/harness.dart' show fakeOverrides;

late int appClosed;

Future<GoRouter> start(WidgetTester tester, {String at = AppRoutes.partnerHome}) async {
  final router = createPartnerAppRouter(initialLocation: at);
  await tester.pumpWidget(ProviderScope(overrides: fakeOverrides(), child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router)));
  await settle(tester);
  return router;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);
  }
  await tester.tap(finder.last);
  await settle(tester);
}

String where(GoRouter r) {
  final config = r.routerDelegate.currentConfiguration;
  final last = config.last;
  return Uri.parse(last is ImperativeRouteMatch ? last.matches.uri.toString() : config.uri.toString()).path;
}

void main() {
  setUp(() {
    appClosed = 0;
    SharedPreferences.setMockInitialValues({});
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') appClosed++;
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
  });

  testWidgets('Home → Account → Back returns to Home', (tester) async {
    final r = await start(tester);
    await tester.tap(find.byType(VelixAvatar));
    await settle(tester);
    expect(where(r), AppRoutes.partnerProfile);
    await back(tester);
    expect(where(r), AppRoutes.partnerHome);
    expect(appClosed, 0);
  });

  testWidgets('Cars → Add a car → Back returns to Cars; Back again goes Home', (tester) async {
    final r = await start(tester);
    await tester.tap(find.text('Cars').last);
    await settle(tester);
    await tapText(tester, 'Add a car');
    expect(where(r), AppRoutes.addVehicle);
    await back(tester);
    expect(where(r), AppRoutes.myVehicles);
    await back(tester);
    expect(where(r), AppRoutes.partnerHome);
    expect(appClosed, 0);
  });

  testWidgets('Back on Bookings or Earnings goes Home, not out of the app', (tester) async {
    final r = await start(tester);
    for (final tab in ['Bookings', 'Earnings']) {
      await tester.tap(find.text(tab).last);
      await settle(tester);
      await back(tester);
      expect(where(r), AppRoutes.partnerHome, reason: tab);
    }
    expect(appClosed, 0);
  });

  testWidgets('Account → Support → Back → Back → Home; then twice more closes the app', (tester) async {
    final r = await start(tester);
    await tester.tap(find.byType(VelixAvatar));
    await settle(tester);
    await tapText(tester, 'Support and disputes');
    expect(where(r), AppRoutes.supportDisputes);
    await back(tester);
    expect(where(r), AppRoutes.partnerProfile);
    await back(tester);
    expect(where(r), AppRoutes.partnerHome);
    await back(tester);
    expect(appClosed, 0);
    expect(find.text('Press back again to close Velix Partner'), findsOneWidget);
    await back(tester);
    expect(appClosed, 1);
  });

  testWidgets('sign in → Create an account → Back returns to where sign-in was opened from', (tester) async {
    final r = await start(tester, at: AppRoutes.vendorOnboarding1);
    await tapText(tester, 'Sign in');
    expect(where(r), AppRoutes.partnerSignIn);
    await back(tester);
    expect(where(r), AppRoutes.vendorOnboarding1);
    expect(appClosed, 0);
  });
}
