// The payout account form: the bank's own name for the account appears once a bank and all 10
// digits are in, Save stays off until then, and a bank refusal is shown, not saved.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/features/profile/bank_account_sheet.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

import '../test_screens/harness.dart' show FakePayments, fakeOverrides;

class _Refusing extends FakePayments {
  @override
  Future<BankDetails> resolveBankAccount({required String bankCode, required String accountNumber}) async =>
      throw ApiException("We couldn't find that account. Check the account number and the bank.", statusCode: 422);
}

Future<void> pump(WidgetTester tester, {IPaymentRepository? payments}) async {
  SharedPreferences.setMockInitialValues({});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
  await tester.pumpWidget(ProviderScope(
    overrides: [...fakeOverrides(), if (payments != null) paymentRepoProvider.overrideWithValue(payments)],
    child: MaterialApp(theme: AppTheme.lightTheme, home: const Scaffold(body: SingleChildScrollView(child: BankAccountSheet()))),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Choose your bank'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Access Bank'));
  await tester.pumpAndSettle();
}

FilledButton saveButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.ancestor(of: find.text('Save payout account'), matching: find.byType(FilledButton)));

void main() {
  testWidgets('shows the name the bank confirms, and only then allows saving', (tester) async {
    await pump(tester);
    expect(saveButton(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), '06900000');
    await tester.pumpAndSettle();
    expect(saveButton(tester).onPressed, isNull, reason: 'not 10 digits yet');
    await tester.enterText(find.byType(TextFormField), '0690000032');
    await tester.pumpAndSettle();
    expect(find.text('LEKKI PRESTIGE MOTORS LTD'), findsOneWidget);
    expect(find.text('Name confirmed by Access Bank'), findsOneWidget);
    expect(saveButton(tester).onPressed, isNotNull);
  });

  testWidgets("an account the bank doesn't know is shown as a problem and can't be saved", (tester) async {
    await pump(tester, payments: _Refusing());
    await tester.enterText(find.byType(TextFormField), '0000000000');
    await tester.pumpAndSettle();
    expect(find.textContaining("couldn't find that account"), findsOneWidget);
    expect(saveButton(tester).onPressed, isNull);
  });
}
