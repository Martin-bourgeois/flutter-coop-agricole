import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/collection.dart';
import '../models/producer.dart';
import '../models/sync_report.dart';
import '../models/wallet_operation.dart';
import '../services/local_store.dart';
import '../services/payment_sync.dart';
import '../services/wallet_gateway.dart';

export '../models/sync_report.dart';

/// État de l'application : producteurs et collectes, et lancement de la synchronisation.
///
/// Principe « hors connexion d'abord » : tout est enregistré localement d'abord,
/// puis envoyé à l'API quand le réseau est disponible. La logique de paiement est
/// dans [PaymentSync] ; cette classe ne fait que tenir les données, les persister
/// et planifier les synchronisations.
class CoopState extends ChangeNotifier {
  CoopState({
    required this.store,
    required this.gateway,
    required String coopWalletId,
    String Function()? newId,
  })  : _payments = PaymentSync(gateway: gateway, coopWalletId: coopWalletId),
        _newId = newId ?? _randomId;

  final LocalStore store;
  final WalletGateway gateway;
  final PaymentSync _payments;
  final String Function() _newId;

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

  int get amountPaid => collections
      .where((c) => c.status == PaymentStatus.paid)
      .fold(0, (sum, c) => sum + c.amount);

  /// true tant qu'une collecte attend d'être envoyée (les échecs demandent une action humaine).
  bool get hasPendingWork =>
      collections.any((c) => c.status == PaymentStatus.pending);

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
    _checkQuantityAndPrice(quantityKg, unitPrice);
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

  /// Corrige une collecte tant qu'elle n'est pas synchronisée. Une fois envoyée à l'API
  /// (paiement réussi ou en échec), elle ne se modifie plus : le paiement doit rester traçable.
  Future<void> updateCollection(
    Collection collection, {
    required String product,
    required double quantityKg,
    required int unitPrice,
  }) async {
    if (collection.status != PaymentStatus.pending) {
      throw StateError(
          'Seule une collecte non synchronisée peut être modifiée');
    }
    _checkQuantityAndPrice(quantityKg, unitPrice);
    final updated = collection.copyWith(
        product: product, quantityKg: quantityKg, unitPrice: unitPrice);
    collections = [
      for (final c in collections) c.id == collection.id ? updated : c,
    ];
    await store.saveCollections(collections);
    notifyListeners();
  }

  /// Remet une collecte en échec dans la file d'attente (après correction, ex. solde rechargé).
  Future<void> retry(Collection collection) async {
    collection
      ..status = PaymentStatus.pending
      ..lastError = null;
    await store.saveCollections(collections);
    notifyListeners();
  }

  /// Envoie à l'API tout ce qui est en attente. Un seul passage à la fois.
  Future<SyncReport> sync() async {
    if (syncing) return SyncReport();
    syncing = true;
    notifyListeners();

    SyncReport? report;
    try {
      report =
          await _payments.run(producers: producers, collections: collections);
      return report;
    } finally {
      await store.saveProducers(producers);
      await store.saveCollections(collections);
      syncing = false;
      lastSyncMessage =
          report?.summary ?? 'La synchronisation a été interrompue.';
      notifyListeners();
    }
  }

  /// Relevé d'un producteur, lu sur l'API (inclut les remboursements).
  Future<List<WalletOperation>> statementFor(Producer producer) async {
    if (!producer.hasWallet) return [];
    return gateway.history(producer.walletId!);
  }

  static void _checkQuantityAndPrice(double quantityKg, int unitPrice) {
    if (quantityKg <= 0 || unitPrice <= 0) {
      throw ArgumentError('La quantité et le prix doivent être positifs');
    }
  }

  static final _random = Random();

  static String _randomId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_random.nextInt(1 << 32).toRadixString(36)}';
}
