import 'package:coop_agricole/main.dart';
import 'package:coop_agricole/services/local_store.dart';
import 'package:coop_agricole/models/wallet_operation.dart';
import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:coop_agricole/state/coop_state.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoopGateway implements WalletGateway {
  @override
  Future<void> verifyWallet({required String walletId, required String ownerName}) async {}

  @override
  Future<List<WalletOperation>> history(String walletId) async => [];

  @override
  Future<String> createWallet(
          {required String ownerName, required String phone}) async =>
      'wallet-test';

  @override
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  }) async =>
      'transaction-test';
}

void main() {
  testWidgets('affiche les onglets Collectes et Producteurs', (tester) async {
    final state = CoopState(
      store: MemoryStore(),
      gateway: _NoopGateway(),
      coopWalletId: 'wallet-coop',
    );
    await state.load();
    addTearDown(state.dispose);

    await tester.pumpWidget(CoopApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('Coop Agricole'), findsOneWidget);
    expect(find.text('Collectes'), findsOneWidget);
    expect(find.text('Producteurs'), findsOneWidget);
    expect(
        find.text(
            'Ajoutez d’abord un producteur dans l’onglet « Producteurs ».'),
        findsOneWidget);

    await tester.tap(find.text('Producteurs'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun producteur pour le moment.'), findsOneWidget);
  });
}
