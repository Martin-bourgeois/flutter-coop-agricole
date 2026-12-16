import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/collection.dart';
import '../models/producer.dart';
import '../models/wallet_operation.dart';
import '../services/local_store.dart';
import '../services/wallet_gateway.dart';

/// Résultat d'une synchronisation.
class SyncReport {
  SyncReport({
    this.walletsCreated = 0,
    this.identitiesConfirmed = 0,
    this.paid = 0,
    this.failed = 0,
    this.awaitingIdentity = 0,
    this.offline = false,
    this.configurationError,
  });

  int walletsCreated;
  int identitiesConfirmed;
  int paid;
  int failed;

  /// Collectes gardées en attente parce que le producteur n'a pas encore été contrôlé
  int awaitingIdentity;
  String? configurationError;

  /// true si la synchronisation s'est arrêtée faute de réseau (rien n'est perdu)
  bool offline;

  String get summary {
    if (configurationError != null) return configurationError!;
    if (offline && paid == 0 && walletsCreated == 0) {
      return 'Pas de connexion : les données sont conservées et seront envoyées plus tard.';
    }
    final parts = <String>[
      if (walletsCreated > 0) '$walletsCreated portefeuille(s) créé(s)',
      if (identitiesConfirmed > 0) '$identitiesConfirmed identité(s) confirmée(s)',
      if (paid > 0) '$paid paiement(s) effectué(s)',
      if (awaitingIdentity > 0) '$awaitingIdentity paiement(s) attendent le contrôle d’identité',
      if (failed > 0) '$failed paiement(s) en échec',
      if (offline) 'connexion perdue en cours de route',
    ];
    return parts.isEmpty ? 'Tout est à jour.' : '${parts.join(', ')}.';
  }
}

/// État de l'application : producteurs, collectes et synchronisation des paiements.
///
/// Principe « hors connexion d'abord » : tout est enregistré localement d'abord,
/// puis envoyé à l'API quand le réseau est disponible. Chaque paiement utilise
/// l'identifiant de la collecte comme clé d'idempotence : si la connexion coupe
/// pendant l'envoi, le renvoi ne paie pas le producteur deux fois.
class CoopState extends ChangeNotifier {
  CoopState(
      {required this.store, required this.gateway, required this.coopWalletId});

  final LocalStore store;
  final WalletGateway gateway;

  /// Portefeuille de la coopérative, qui paie les producteurs.
  final String coopWalletId;

  final _random = Random();
  Timer? _autoSyncTimer;

  List<Producer> producers = [];
  List<Collection> collections = [];
  bool syncing = false;
  String? lastSyncMessage;

  Future<void> load() async {
    producers = await store.loadProducers();
    collections = await store.loadCollections();
    notifyListeners();
  }

  Producer? producerById(String id) {
    for (final p in producers) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<Collection> get pendingCollections =>
      collections.where((c) => c.status != PaymentStatus.paid).toList();

  int get amountToPay => pendingCollections.fold(0, (sum, c) => sum + c.amount);

  /// true tant qu'une collecte attend d'être envoyée (les échecs demandent une action humaine).
  bool get hasPendingWork => collections.any((c) => c.status == PaymentStatus.pending);

  bool get autoSyncActive => _autoSyncTimer != null;

  /// Relance la synchronisation à intervalle régulier tant qu'il reste des collectes en attente.
  /// Une saisie faite sans réseau part donc dès que la connexion revient, sans appui sur le bouton.
  void startAutoSync({Duration interval = const Duration(seconds: 30)}) {
    stopAutoSync();
    _autoSyncTimer = Timer.periodic(interval, (_) {
      if (hasPendingWork && !syncing) sync();
    });
  }

  void stopAutoSync() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
  }

  @override
  void dispose() {
    stopAutoSync();
    super.dispose();
  }

  int get amountPaid => collections
      .where((c) => c.status == PaymentStatus.paid)
      .fold(0, (sum, c) => sum + c.amount);

  /// [identityChecked] : l'agent a contrôlé la pièce d'identité du producteur sur place.
  Future<Producer> addProducer({
    required String name,
    required String village,
    required String phone,
    bool identityChecked = false,
  }) async {
    final producer = Producer(
        id: _newId(),
        name: name.trim(),
        village: village.trim(),
        phone: phone.trim(),
        identityChecked: identityChecked);
    producers = [...producers, producer];
    await store.saveProducers(producers);
    notifyListeners();
    return producer;
  }

  Future<Collection> addCollection({
    required String producerId,
    required String product,
    required double quantityKg,
    required int unitPrice,
  }) async {
    if (producerById(producerId) == null) {
      throw ArgumentError('Producteur inconnu');
    }
    if (quantityKg <= 0 || unitPrice <= 0) {
      throw ArgumentError('La quantité et le prix doivent être positifs');
    }
    final collection = Collection(
      id: _newId(),
      producerId: producerId,
      product: product,
      quantityKg: quantityKg,
      unitPrice: unitPrice,
      collectedAt: DateTime.now(),
    );
    collections = [collection, ...collections];
    await store.saveCollections(collections);
    notifyListeners();
    return collection;
  }

  /// Remet une collecte en échec dans la file d'attente (après correction, ex. solde rechargé).
  Future<void> retry(Collection collection) async {
    collection
      ..status = PaymentStatus.pending
      ..lastError = null;
    await store.saveCollections(collections);
    notifyListeners();
  }

  /// Envoie à l'API tout ce qui est en attente : création des portefeuilles, puis paiements.
  Future<SyncReport> sync() async {
    if (syncing) return SyncReport();
    syncing = true;
    notifyListeners();

    final report = SyncReport();
    try {
      if (pendingCollections.isNotEmpty && coopWalletId.trim().isEmpty) {
        report.configurationError =
            'Configurez COOP_WALLET_ID pour autoriser les paiements.';
      } else {
        await _createMissingWallets(report);
        if (!report.offline) await _confirmIdentities(report);
        if (!report.offline) await _payPendingCollections(report);
      }
    } finally {
      await store.saveProducers(producers);
      await store.saveCollections(collections);
      syncing = false;
      lastSyncMessage = report.summary;
      notifyListeners();
    }
    return report;
  }

  Future<void> _createMissingWallets(SyncReport report) async {
    for (final producer in producers.where((p) => !p.hasWallet)) {
      try {
        producer.walletId = await gateway.createWallet(
            ownerName: producer.name, phone: producer.phone);
        report.walletsCreated++;
      } on WalletApiException {
        // Numéro invalide ou déjà utilisé : on passe au suivant, à corriger manuellement
        continue;
      } catch (_) {
        report.offline = true;
        return;
      }
    }
  }

  /// La caisse confirme le titulaire des producteurs contrôlés sur place. Un producteur
  /// refusé par l'API reste non vérifié : ses collectes attendent, elles ne sont pas en échec.
  Future<void> _confirmIdentities(SyncReport report) async {
    for (final producer in producers.where(
        (p) => p.hasWallet && p.identityChecked && !p.identityVerified)) {
      try {
        await gateway.verifyWallet(walletId: producer.walletId!, ownerName: producer.name);
        producer.identityVerified = true;
        report.identitiesConfirmed++;
      } on WalletApiException {
        continue;
      } catch (_) {
        report.offline = true;
        return;
      }
    }
  }

  Future<void> _payPendingCollections(SyncReport report) async {
    final pending =
        collections.where((c) => c.status == PaymentStatus.pending).toList();
    for (final collection in pending) {
      final producer = producerById(collection.producerId);
      if (producer?.walletId == null) continue;
      if (!producer!.identityVerified) {
        report.awaitingIdentity++;
        continue;
      }

      try {
        collection.transactionId = await gateway.transfer(
          fromWalletId: coopWalletId,
          toWalletId: producer.walletId!,
          amount: collection.amount,
          idempotencyKey: 'collecte-${collection.id}',
          reference: '${collection.product} ${collection.quantityKg} kg',
        );
        collection
          ..status = PaymentStatus.paid
          ..lastError = null;
        report.paid++;
      } on WalletApiException catch (e) {
        collection
          ..status = PaymentStatus.failed
          ..lastError = e.message;
        report.failed++;
      } catch (_) {
        // Coupure réseau : la collecte reste « pending », elle sera renvoyée avec la même clé
        report.offline = true;
        return;
      }
    }
  }

  /// Relevé d'un producteur, lu sur l'API (inclut les remboursements)
  Future<List<WalletOperation>> statementFor(Producer producer) async {
    if (!producer.hasWallet) return [];
    return gateway.history(producer.walletId!);
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_random.nextInt(1 << 32).toRadixString(36)}';
}
