import 'dart:convert';

import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('crée un portefeuille via l’endpoint NestJS', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/wallets');
      expect(request.headers['content-type'], contains('application/json'));
      expect(request.headers['x-api-key'], 'cle-test');
      expect(jsonDecode(request.body), {
        'ownerName': 'Awa',
        'phone': '+2290197000002',
      });
      return http.Response(jsonEncode({'id': 'wallet-123'}), 201);
    });

    final gateway =
        HttpWalletGateway(
            baseUrl: 'http://localhost:3001', apiKey: 'cle-test', client: client);

    expect(
        await gateway.createWallet(ownerName: 'Awa', phone: '+2290197000002'),
        'wallet-123');
    client.close();
  });

  test('transfère avec montant XOF entier et clé d’idempotence', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/transfers');
      expect(request.headers['idempotency-key'], 'collecte-abc');
      expect(request.headers['x-api-key'], 'cle-test');
      expect(jsonDecode(request.body), {
        'fromWalletId': 'wallet-coop',
        'toWalletId': 'wallet-producer',
        'amount': 30000,
        'reference': 'Soja 100.0 kg',
      });
      return http.Response(jsonEncode({'id': 'transaction-123'}), 201);
    });

    final gateway =
        HttpWalletGateway(
            baseUrl: 'http://localhost:3001', apiKey: 'cle-test', client: client);

    expect(
      await gateway.transfer(
        fromWalletId: 'wallet-coop',
        toWalletId: 'wallet-producer',
        amount: 30000,
        idempotencyKey: 'collecte-abc',
        reference: 'Soja 100.0 kg',
      ),
      'transaction-123',
    );
    client.close();
  });

  test('convertit une erreur métier NestJS en WalletApiException', () async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({
          'message': ['Solde insuffisant']
        }),
        422));
    final gateway =
        HttpWalletGateway(
            baseUrl: 'http://localhost:3001', apiKey: 'cle-test', client: client);

    await expectLater(
      gateway.transfer(
        fromWalletId: 'wallet-coop',
        toWalletId: 'wallet-producer',
        amount: 30000,
        idempotencyKey: 'collecte-abc',
      ),
      throwsA(
        isA<WalletApiException>()
            .having((error) => error.statusCode, 'statusCode', 422)
            .having((error) => error.message, 'message', 'Solde insuffisant'),
      ),
    );
    client.close();
  });

  test('signale une clé API refusée par le serveur', () async {
    final client = MockClient((_) async => http.Response(jsonEncode({'message': 'Unauthorized'}), 401));
    final gateway = HttpWalletGateway(baseUrl: 'http://localhost:3001', apiKey: 'mauvaise', client: client);

    await expectLater(
      gateway.createWallet(ownerName: 'Awa', phone: '+2290197000002'),
      throwsA(isA<WalletApiException>().having((e) => e.message, 'message', contains('Clé API refusée'))),
    );
    client.close();
  });
}
