import 'package:coop_agricole/models/producer.dart';
import 'package:coop_agricole/models/wallet_operation.dart';
import 'package:coop_agricole/screens/login_screen.dart';
import 'package:coop_agricole/screens/statement_sheet.dart';
import 'package:coop_agricole/services/local_store.dart';
import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:coop_agricole/state/coop_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _StatementGateway implements WalletGateway {
  @override
  Future<String> createWallet({required String ownerName, required String phone}) async => 'w';
  @override
  Future<void> verifyWallet({required String walletId, required String ownerName}) async {}
  @override
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  }) async =>
      'tx';

  @override
  Future<List<WalletOperation>> history(String walletId) async => [
        WalletOperation(
          id: 'r1',
          type: 'REFUND',
          amount: 10000,
          createdAt: DateTime(2026, 12, 11, 8, 30),
          isCredit: false,
          reference: 'Pesée erronée',
          refundOfId: 't1',
        ),
        WalletOperation(
          id: 't1',
          type: 'TRANSFER',
          amount: 10000,
          createdAt: DateTime(2026, 12, 10, 14, 0),
          isCredit: true,
          reference: 'Soja 65 kg',
        ),
      ];
}

void main() {
  test('lit les opérations et distingue remboursements, paiements reçus et envois', () {
    final refund = WalletOperation.fromApi({
      'id': 'r', 'type': 'REFUND', 'amount': 500, 'createdAt': '2026-12-11T08:30:00.000Z',
      'fromWalletId': 'prod', 'toWalletId': 'coop', 'refundOfId': 't',
    }, walletId: 'coop');
    expect(refund.isRefund, isTrue);
    expect(refund.isCredit, isTrue);
    expect(refund.label, 'Remboursement');

    final sent = WalletOperation.fromApi({
      'id': 's', 'type': 'TRANSFER', 'amount': 300, 'createdAt': '2026-12-11T08:30:00.000Z',
      'fromWalletId': 'coop', 'toWalletId': 'prod',
    }, walletId: 'coop');
    expect(sent.isCredit, isFalse);
    expect(sent.label, 'Virement envoyé');
  });

  testWidgets('le relevé d’un producteur affiche les remboursements', (tester) async {
    final state = CoopState(store: MemoryStore(), gateway: _StatementGateway(), coopWalletId: 'coop');
    final producer = Producer(
      id: 'p', name: 'Awa Dossou', village: 'Djougou', phone: '+2290197000020', walletId: 'w-awa',
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: StatementSheet(state: state, producer: producer)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Awa Dossou'), findsOneWidget);
    expect(find.text('Remboursement'), findsOneWidget);
    expect(find.text('Paiement reçu'), findsOneWidget);
    expect(find.textContaining('Pesée erronée'), findsOneWidget);
  });

  testWidgets('la connexion refuse une clé trop courte et transmet une clé valide', (tester) async {
    String? submitted;
    await tester.pumpWidget(MaterialApp(
      home: LoginScreen(onSubmit: (key) async {
        submitted = key;
        return null;
      }),
    ));

    await tester.enterText(find.byType(TextFormField), 'court');
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    expect(find.text('Clé trop courte'), findsOneWidget);
    expect(submitted, isNull);

    await tester.enterText(find.byType(TextFormField), 'cle-caisse-2026');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(submitted, 'cle-caisse-2026');
  });
}
