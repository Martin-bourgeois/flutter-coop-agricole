import '../models/collection.dart';
import '../models/producer.dart';
import '../models/sync_report.dart';
import 'wallet_gateway.dart';

/// Envoie à l'API les opérations en attente : création des portefeuilles, contrôle
/// d'identité confirmé par la caisse, puis paiement de chaque collecte.
///
/// Ne possède aucun état : il lit les listes fournies et met à jour leurs éléments
/// (statut, identifiants). La persistance et la planification restent à l'appelant.
class PaymentSync {
  PaymentSync({required this.gateway, required this.coopWalletId});

  final WalletGateway gateway;

  /// Portefeuille de la coopérative, qui paie les producteurs.
  final String coopWalletId;

  Future<SyncReport> run({
    required List<Producer> producers,
    required List<Collection> collections,
  }) async {
    final report = SyncReport();
    final pending =
        collections.where((c) => c.status == PaymentStatus.pending).toList();

    if (pending.isNotEmpty && coopWalletId.trim().isEmpty) {
      report.configurationError =
          'Configurez COOP_WALLET_ID pour autoriser les paiements.';
      return report;
    }

    await _createMissingWallets(producers, report);
    if (report.offline) return report;
    await _confirmIdentities(producers, report);
    if (report.offline) return report;
    await _payPending(pending, producers, report);
    return report;
  }

  Future<void> _createMissingWallets(
      List<Producer> producers, SyncReport report) async {
    for (final producer in producers.where((p) => !p.hasWallet)) {
      try {
        producer.walletId = await gateway.createWallet(
            ownerName: producer.name, phone: producer.phone);
        report.walletsCreated++;
      } on WalletApiException {
        // Numéro invalide ou déjà utilisé : on passe au suivant, à corriger manuellement.
        continue;
      } catch (_) {
        report.offline = true;
        return;
      }
    }
  }

  /// La caisse confirme le titulaire des producteurs contrôlés sur place. Un producteur
  /// refusé par l'API reste non vérifié : ses collectes attendent, elles ne sont pas en échec.
  Future<void> _confirmIdentities(
      List<Producer> producers, SyncReport report) async {
    for (final producer in producers.where(
        (p) => p.hasWallet && p.identityChecked && !p.identityVerified)) {
      try {
        await gateway.verifyWallet(
            walletId: producer.walletId!, ownerName: producer.name);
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

  Future<void> _payPending(List<Collection> pending, List<Producer> producers,
      SyncReport report) async {
    final byId = {for (final p in producers) p.id: p};
    for (final collection in pending) {
      final producer = byId[collection.producerId];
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
        // Coupure réseau : la collecte reste « pending », elle sera renvoyée avec la même clé.
        report.offline = true;
        return;
      }
    }
  }
}
