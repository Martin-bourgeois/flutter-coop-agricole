import 'dart:io';

import 'package:coop_agricole/models/collection.dart';
import 'package:coop_agricole/models/wallet_operation.dart';
import 'package:coop_agricole/services/local_store.dart';
import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:coop_agricole/state/coop_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Passerelle hors ligne : ces tests ne touchent pas au réseau.
class _OfflineGateway implements WalletGateway {
  @override
  Future<String> createWallet(
          {required String ownerName, required String phone}) =>
      Future.error(const SocketException('hors ligne'));

  @override
  Future<void> verifyWallet(
          {required String walletId, required String ownerName}) =>
      Future.error(const SocketException('hors ligne'));

  @override
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  }) =>
      Future.error(const SocketException('hors ligne'));

  @override
  Future<List<WalletOperation>> history(String walletId) async => [];
}

Future<({CoopState state, MemoryStore store})> _stateWithProducer() async {
  final store = MemoryStore();
  var seq = 0;
  final state = CoopState(
    store: store,
    gateway: _OfflineGateway(),
    coopWalletId: 'coop-wallet',
    newId: () => 'id-${++seq}',
  );
  await state.load();
  await state.addProducer(
      name: 'Aïcha Dossou', village: 'Zangnanado', phone: '+2290197000001');
  return (state: state, store: store);
}

void main() {
  test(
      'une collecte non synchronisée se corrige, le montant est recalculé et sauvegardé',
      () async {
    final (:state, :store) = await _stateWithProducer();
    final producerId = state.producers.single.id;
    final collection = await state.addCollection(
        producerId: producerId,
        product: 'Maïs',
        quantityKg: 100,
        unitPrice: 175);

    await state.updateCollection(collection,
        product: 'Soja', quantityKg: 80, unitPrice: 300);

    final current = state.collections.single;
    expect(current.id, collection.id,
        reason: 'même identifiant, donc même clé d’idempotence');
    expect(current.product, 'Soja');
    expect(current.amount, 24000);
    expect(current.status, PaymentStatus.pending);
    expect(current.collectedAt, collection.collectedAt);

    final saved = await store.loadCollections();
    expect(saved.single.amount, 24000,
        reason: 'la correction survit à un redémarrage');
  });

  test('une collecte déjà payée ne se modifie plus', () async {
    final (:state, store: _) = await _stateWithProducer();
    final collection = await state.addCollection(
        producerId: state.producers.single.id,
        product: 'Maïs',
        quantityKg: 10,
        unitPrice: 175);
    collection.status = PaymentStatus.paid;

    expect(
      () => state.updateCollection(collection,
          product: 'Maïs', quantityKg: 20, unitPrice: 175),
      throwsStateError,
    );
    expect(state.collections.single.quantityKg, 10);
  });

  test(
      'une collecte en échec ne se modifie pas non plus : le paiement doit rester traçable',
      () async {
    final (:state, store: _) = await _stateWithProducer();
    final collection = await state.addCollection(
        producerId: state.producers.single.id,
        product: 'Maïs',
        quantityKg: 10,
        unitPrice: 175);
    collection.status = PaymentStatus.failed;

    expect(
      () => state.updateCollection(collection,
          product: 'Maïs', quantityKg: 20, unitPrice: 175),
      throwsStateError,
    );
  });

  test('une correction avec une quantité ou un prix nul est refusée', () async {
    final (:state, store: _) = await _stateWithProducer();
    final collection = await state.addCollection(
        producerId: state.producers.single.id,
        product: 'Maïs',
        quantityKg: 10,
        unitPrice: 175);

    expect(
      () => state.updateCollection(collection,
          product: 'Maïs', quantityKg: 0, unitPrice: 175),
      throwsArgumentError,
    );
    expect(state.collections.single.quantityKg, 10);
  });

  test('l’identifiant injecté sert aux producteurs et aux collectes', () async {
    final (:state, store: _) = await _stateWithProducer();
    expect(state.producers.single.id, 'id-1');
    final collection = await state.addCollection(
        producerId: 'id-1',
        product: 'Riz paddy',
        quantityKg: 5,
        unitPrice: 160);
    expect(collection.id, 'id-2');
  });
}
