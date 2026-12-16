import 'dart:convert';

import 'package:coop_agricole/main.dart';
import 'package:coop_agricole/models/collection.dart';
import 'package:coop_agricole/services/demo_seed.dart';
import 'package:coop_agricole/services/local_store.dart';
import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:coop_agricole/state/coop_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _authHeaders = {'X-Api-Key': walletApiKey};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('synchronise les collectes de l’app mobile vers NestJS',
      (tester) async {
    expect(apiUrl, isNotEmpty);
    expect(coopWalletId, isNotEmpty);
    expect(walletApiKey, isNotEmpty);

    final coopResponse =
        await http.get(Uri.parse('$apiUrl/wallets/$coopWalletId'), headers: _authHeaders);
    expect(coopResponse.statusCode, 200);
    final balanceBefore = (jsonDecode(coopResponse.body)
        as Map<String, dynamic>)['balance'] as int;

    await (await SharedPreferences.getInstance()).clear();
    final state = CoopState(
      store: SharedPrefsStore(),
      gateway: HttpWalletGateway(baseUrl: apiUrl, apiKey: walletApiKey),
      coopWalletId: coopWalletId,
    );
    await state.load();
    await seedDemoData(state);
    await tester.pumpWidget(CoopApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Producteurs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    final phone =
        '+22901${(DateTime.now().microsecondsSinceEpoch % 100000000).toString().padLeft(8, '0')}';
    await tester.enterText(
        find.byType(TextFormField).at(0), 'Producteur de test');
    await tester.enterText(find.byType(TextFormField).at(1), 'Djougou');
    await tester.enterText(find.byType(TextFormField).at(2), phone);
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Collectes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Awa Dossou (Djougou)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Producteur de test (Djougou)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '10');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Synchroniser'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(state.collections, hasLength(3));
    expect(
        state.collections
            .every((collection) => collection.status == PaymentStatus.paid),
        isTrue);
    expect(state.producers, hasLength(3));
    expect(
        state.producers.every((producer) => producer.walletId != null), isTrue);

    final coopAfter =
        await http.get(Uri.parse('$apiUrl/wallets/$coopWalletId'), headers: _authHeaders);
    expect(coopAfter.statusCode, 200);
    final totalPaid = state.collections
        .fold<int>(0, (total, collection) => total + collection.amount);
    expect(
      (jsonDecode(coopAfter.body) as Map<String, dynamic>)['balance'],
      balanceBefore - totalPaid,
    );

    for (final producer in state.producers) {
      final response =
          await http.get(Uri.parse('$apiUrl/wallets/${producer.walletId}'), headers: _authHeaders);
      expect(response.statusCode, 200);
      expect(
        (jsonDecode(response.body) as Map<String, dynamic>)['balance'],
        state.collections
            .firstWhere((collection) => collection.producerId == producer.id)
            .amount,
      );
    }
  });
}
