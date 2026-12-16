import 'package:coop_agricole/models/collection.dart';
import 'package:coop_agricole/models/producer.dart';
import 'package:coop_agricole/models/wallet_operation.dart';
import 'package:coop_agricole/services/local_store.dart';
import 'package:coop_agricole/services/wallet_gateway.dart';
import 'package:coop_agricole/state/coop_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// API simulée : crée les portefeuilles, confirme les titulaires et refuse les paiements non vérifiés.
class ApiGateway implements WalletGateway {
  final verified = <String>{};
  final paid = <String>[];
  int _seq = 0;

  @override
  Future<String> createWallet({required String ownerName, required String phone}) async => 'w-${++_seq}';

  @override
  Future<void> verifyWallet({required String walletId, required String ownerName}) async {
    verified.add(walletId);
  }

  @override
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  }) async {
    if (!verified.contains(toWalletId)) {
      throw WalletApiException(422, 'Le destinataire n’a pas d’identité vérifiée : paiement refusé');
    }
    paid.add(idempotencyKey);
    return 'tx-${paid.length}';
  }

  @override
  Future<List<WalletOperation>> history(String walletId) async => [];
}

void main() {
  late ApiGateway gateway;
  late CoopState state;

  setUp(() {
    gateway = ApiGateway();
    state = CoopState(store: MemoryStore(), gateway: gateway, coopWalletId: 'coop');
  });

  test('un producteur contrôlé sur place est confirmé par la caisse, puis payé', () async {
    final p = await state.addProducer(
        name: 'Awa Dossou', village: 'Djougou', phone: '+2290197000010', identityChecked: true);
    await state.addCollection(producerId: p.id, product: 'Soja', quantityKg: 65, unitPrice: 300);

    final report = await state.sync();

    expect(report.identitiesConfirmed, 1);
    expect(report.paid, 1);
    expect(report.failed, 0);
    expect(state.collections.single.status, PaymentStatus.paid);
    expect(state.producerById(p.id)!.identityVerified, isTrue);
  });

  test('sans contrôle d’identité, la collecte attend : elle n’est ni payée ni en échec', () async {
    final p = await state.addProducer(name: 'Kossi', village: 'Natitingou', phone: '+2290197000011');
    await state.addCollection(producerId: p.id, product: 'Maïs', quantityKg: 10, unitPrice: 175);

    final report = await state.sync();

    expect(report.awaitingIdentity, 1);
    expect(report.paid, 0);
    expect(report.failed, 0);
    expect(state.collections.single.status, PaymentStatus.pending);
    expect(gateway.paid, isEmpty);
    expect(state.hasPendingWork, isTrue);
  });

  test('un producteur contrôlé mais refusé par l’API reste en attente, sans paiement', () async {
    final refusing = CoopState(store: MemoryStore(), gateway: _RefusingVerifier(), coopWalletId: 'coop');
    final p = await refusing.addProducer(
        name: 'Adjoa', village: 'Parakou', phone: '+2290197000013', identityChecked: true);
    await refusing.addCollection(producerId: p.id, product: 'Karité', quantityKg: 20, unitPrice: 200);

    final report = await refusing.sync();

    expect(report.identitiesConfirmed, 0);
    expect(report.paid, 0);
    expect(refusing.collections.single.status, PaymentStatus.pending);
    expect(refusing.producerById(p.id)!.identityVerified, isFalse);
  });

  test('le champ de vérification survit à un redémarrage de l’app', () {
    final p = Producer(
      id: 'p',
      name: 'Awa',
      village: 'Djougou',
      phone: '+2290197000014',
      walletId: 'w-1',
      identityChecked: true,
      identityVerified: true,
    );
    final back = Producer.fromJson(p.toJson());
    expect(back.identityChecked, isTrue);
    expect(back.identityVerified, isTrue);
    // Anciennes données sans les nouveaux champs : non contrôlé, non vérifié
    final legacy = Producer.fromJson({
      'id': 'old', 'name': 'Ancien', 'village': 'Ouaké', 'phone': '+2290197000015', 'walletId': null,
    });
    expect(legacy.identityChecked, isFalse);
    expect(legacy.identityVerified, isFalse);
  });
}

class _RefusingVerifier extends ApiGateway {
  @override
  Future<void> verifyWallet({required String walletId, required String ownerName}) async {
    throw WalletApiException(422, 'Le nom confirmé ne correspond pas au titulaire du portefeuille');
  }
}
