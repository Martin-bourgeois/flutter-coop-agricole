import 'dart:io';

import 'package:coop_agricole/models/collection.dart';
import 'package:coop_agricole/models/wallet_operation.dart';
import 'package:coop_agricole/services/local_store.dart';
import 'package:coop_agricole/services/demo_seed.dart';
import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:coop_agricole/state/coop_state.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

/// Faux serveur : simule l'API de portefeuille, y compris l'idempotence et les coupures réseau.
class FakeGateway implements WalletGateway {
  bool online = true;
  int coopBalance = 1000000;
  final transfersByKey = <String, String>{};
  final paidTo = <String, int>{};
  int _seq = 0;

  @override
  Future<String> createWallet(
      {required String ownerName, required String phone}) async {
    if (!online) throw const SocketException('hors ligne');
    return 'wallet-${++_seq}';
  }

  final verifiedWallets = <String>{};

  @override
  Future<void> verifyWallet({required String walletId, required String ownerName}) async {
    if (!online) throw const SocketException('hors ligne');
    verifiedWallets.add(walletId);
  }

  @override
  Future<List<WalletOperation>> history(String walletId) async => [];

  @override
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  }) async {
    if (!online) throw const SocketException('hors ligne');
    if (!verifiedWallets.contains(toWalletId)) {
      throw WalletApiException(422, 'Le destinataire n’a pas d’identité vérifiée : paiement refusé');
    }
    final existing = transfersByKey[idempotencyKey];
    if (existing != null) return existing; // même clé : pas de second paiement
    if (amount > coopBalance) {
      throw WalletApiException(422, 'Solde insuffisant');
    }
    coopBalance -= amount;
    paidTo[toWalletId] = (paidTo[toWalletId] ?? 0) + amount;
    return transfersByKey[idempotencyKey] = 'tx-${++_seq}';
  }
}

void main() {
  late MemoryStore store;
  late FakeGateway gateway;
  late CoopState state;

  setUp(() {
    store = MemoryStore();
    gateway = FakeGateway();
    state =
        CoopState(store: store, gateway: gateway, coopWalletId: 'coop-wallet');
  });

  test('le montant dû est arrondi au franc', () async {
    final p = await state.addProducer(
        name: 'Koffi', village: 'Djougou', phone: '+2290197000001', identityChecked: true);
    final c = await state.addCollection(
        producerId: p.id, product: 'Maïs', quantityKg: 12.5, unitPrice: 175);
    expect(c.amount, 2188);
  });

  test('les données de démonstration créent des producteurs et collectes cohérents', () async {
    await seedDemoData(state);

    expect(state.producers, hasLength(2));
    expect(state.collections, hasLength(2));
    expect(state.amountToPay, 41463);
    expect(state.collections.every((collection) => collection.status == PaymentStatus.pending), isTrue);
  });

  test('refuse une quantité nulle ou un producteur inconnu', () async {
    final p = await state.addProducer(
        name: 'Koffi', village: 'Djougou', phone: '+2290197000001', identityChecked: true);
    expect(
        () => state.addCollection(
            producerId: p.id, product: 'Soja', quantityKg: 0, unitPrice: 300),
        throwsArgumentError);
    expect(
        () => state.addCollection(
            producerId: 'inconnu',
            product: 'Soja',
            quantityKg: 10,
            unitPrice: 300),
        throwsArgumentError);
  });

  test('hors connexion : tout est conservé localement et rien n’est payé',
      () async {
    gateway.online = false;
    final p = await state.addProducer(
        name: 'Awa', village: 'Parakou', phone: '+2290197000002', identityChecked: true);
    await state.addCollection(
        producerId: p.id, product: 'Soja', quantityKg: 100, unitPrice: 300);

    final report = await state.sync();

    expect(report.offline, isTrue);
    expect(state.pendingCollections, hasLength(1));
    expect(store.collections.single.status, PaymentStatus.pending);
    expect(gateway.paidTo, isEmpty);
  });

  test('au retour du réseau : crée le portefeuille puis paie le producteur',
      () async {
    final p = await state.addProducer(
        name: 'Awa', village: 'Parakou', phone: '+2290197000002', identityChecked: true);
    await state.addCollection(
        producerId: p.id, product: 'Soja', quantityKg: 100, unitPrice: 300);

    final report = await state.sync();

    expect(report.walletsCreated, 1);
    expect(report.paid, 1);
    expect(state.producers.single.walletId, isNotNull);
    expect(state.collections.single.status, PaymentStatus.paid);
    expect(gateway.paidTo[state.producers.single.walletId], 30000);
    expect(state.amountPaid, 30000);
    expect(state.amountToPay, 0);
  });

  test('signale le portefeuille coopératif manquant sans tenter de paiement',
      () async {
    final unconfiguredState =
        CoopState(store: store, gateway: gateway, coopWalletId: '');
    final p = await unconfiguredState.addProducer(
      name: 'Awa',
      village: 'Parakou',
      phone: '+2290197000002',
    );
    await unconfiguredState.addCollection(
      producerId: p.id,
      product: 'Soja',
      quantityKg: 100,
      unitPrice: 300,
    );

    final report = await unconfiguredState.sync();

    expect(report.configurationError, contains('COOP_WALLET_ID'));
    expect(report.summary, contains('COOP_WALLET_ID'));
    expect(report.walletsCreated, 0);
    expect(unconfiguredState.producers.single.walletId, isNull);
    expect(report.paid, 0);
    expect(gateway.paidTo, isEmpty);
  });

  test('une synchronisation rejouée ne paie jamais deux fois (idempotence)',
      () async {
    final p = await state.addProducer(
        name: 'Awa', village: 'Parakou', phone: '+2290197000002', identityChecked: true);
    final c = await state.addCollection(
        producerId: p.id, product: 'Maïs', quantityKg: 50, unitPrice: 200);

    await state.sync();
    // Simule une réponse perdue : l'app croit que le paiement n'est pas parti
    c.status = PaymentStatus.pending;
    await state.sync();

    expect(gateway.paidTo[state.producers.single.walletId], 10000);
    expect(gateway.transfersByKey, hasLength(1));
  });

  test(
      'un solde insuffisant marque la collecte en échec, puis « Réessayer » la remet en file',
      () async {
    gateway.coopBalance = 1000;
    final p = await state.addProducer(
        name: 'Awa', village: 'Parakou', phone: '+2290197000002', identityChecked: true);
    final c = await state.addCollection(
        producerId: p.id, product: 'Karité', quantityKg: 100, unitPrice: 200);

    final report = await state.sync();
    expect(report.failed, 1);
    expect(c.status, PaymentStatus.failed);
    expect(c.lastError, 'Solde insuffisant');

    gateway.coopBalance = 100000;
    await state.retry(c);
    await state.sync();
    expect(c.status, PaymentStatus.paid);
  });

  test('les données survivent à un redémarrage de l’application', () async {
    final p = await state.addProducer(
        name: 'Awa', village: 'Parakou', phone: '+2290197000002', identityChecked: true);
    await state.addCollection(
        producerId: p.id, product: 'Soja', quantityKg: 10, unitPrice: 300);

    final restarted =
        CoopState(store: store, gateway: gateway, coopWalletId: 'coop-wallet');
    await restarted.load();

    expect(restarted.producers.single.name, 'Awa');
    expect(restarted.collections.single.amount, 3000);
  });

  test('synchronise automatiquement après une coupure, sans payer deux fois', () {
    fakeAsync((async) {
      final store = MemoryStore();
      final gateway = FakeGateway()..online = false;
      final state = CoopState(store: store, gateway: gateway, coopWalletId: 'coop-wallet');

      state.startAutoSync(interval: const Duration(seconds: 30));
      expect(state.autoSyncActive, isTrue);

      state.addProducer(name: 'Adjoa', village: 'Djougou', phone: '+2290197000003', identityChecked: true);
      async.flushMicrotasks();
      state.addCollection(producerId: state.producers.single.id, product: 'Maïs', quantityKg: 50, unitPrice: 200);
      async.flushMicrotasks();
      expect(state.hasPendingWork, isTrue);

      // Le réseau est coupé : les tentatives échouent sans rien perdre
      async.elapse(const Duration(seconds: 60));
      async.flushMicrotasks();
      expect(state.collections.single.status, PaymentStatus.pending);

      // Le réseau revient : la collecte part toute seule au prochain tic
      gateway.online = true;
      async.elapse(const Duration(seconds: 30));
      async.flushMicrotasks();
      expect(state.collections.single.status, PaymentStatus.paid);
      expect(gateway.paidTo.values.single, 10000);
      expect(state.hasPendingWork, isFalse);

      state.stopAutoSync();
      expect(state.autoSyncActive, isFalse);
    });
  });
}
