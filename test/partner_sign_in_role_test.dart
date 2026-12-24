// Only partner accounts get into the partner app. A customer account used to sign in and then hit
// "This action is only available to providers" on the first partner action (adding a car).
import 'package:flutter_test/flutter_test.dart';
import 'package:velix_core/velix_core.dart';
import 'package:velix_partner/providers/partner_app_providers.dart';

class FakeAuth implements IAuthRepository {
  FakeAuth({this.role = UserRole.partner, this.saved});
  final UserRole role;
  final UserModel? saved;
  int signOuts = 0;

  static UserModel user(UserRole role) =>
      UserModel(id: 'u1', fullName: 'Ada Obi', email: 'ada@example.com', phone: '+2348000000000', role: role);

  @override
  Future<UserModel?> getCurrentUser({bool refresh = false}) async => saved;
  @override
  Future<UserModel> signIn({required String email, required String password}) async => user(role);
  @override
  Future<UserModel> signInWithGoogle({UserRole role = UserRole.user}) async => user(this.role);
  @override
  Future<void> signOut() async => signOuts++;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class NoPayments implements IPaymentRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  test('a partner account signs in', () async {
    final auth = FakeAuth();
    final n = PartnerAuthNotifier(auth, NoPayments());
    await n.ready;
    expect(await n.signIn('ada@example.com', 'secret'), isTrue);
    expect(n.state.isAuthenticated, isTrue);
    expect(auth.signOuts, 0);
  });

  for (final role in [UserRole.user, UserRole.admin]) {
    test('a ${role.name} account is refused and signed out again, with a message that says what to do', () async {
      final auth = FakeAuth(role: role);
      final n = PartnerAuthNotifier(auth, NoPayments());
      await n.ready;
      expect(await n.signIn('ada@example.com', 'secret'), isFalse);
      expect(n.state.isAuthenticated, isFalse);
      expect(n.state.user, isNull);
      expect(n.state.error, PartnerAuthNotifier.notPartnerMessage);
      expect(auth.signOuts, 1);

      expect(await n.signInWithGoogle(), isFalse);
      expect(auth.signOuts, 2);
    });
  }

  test('a customer session saved before this check is signed out at launch', () async {
    final auth = FakeAuth(saved: FakeAuth.user(UserRole.user));
    final n = PartnerAuthNotifier(auth, NoPayments());
    await n.ready;
    expect(n.state.isAuthenticated, isFalse);
    expect(auth.signOuts, 1);
  });
}
