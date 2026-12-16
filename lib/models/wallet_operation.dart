/// Opération figurant sur le relevé d'un portefeuille.
class WalletOperation {
  WalletOperation({
    required this.id,
    required this.type,
    required this.amount,
    required this.createdAt,
    required this.isCredit,
    this.reference,
    this.refundOfId,
  });

  final String id;

  /// DEPOSIT, WITHDRAWAL, TRANSFER ou REFUND, tel que renvoyé par l'API
  final String type;
  final int amount;
  final DateTime createdAt;

  /// true si le portefeuille reçoit l'argent, false s'il le rend
  final bool isCredit;
  final String? reference;
  final String? refundOfId;

  bool get isRefund => type == 'REFUND';

  /// Libellé lisible pour le relevé du producteur
  String get label {
    if (isRefund) return 'Remboursement';
    return switch (type) {
      'DEPOSIT' => 'Dépôt',
      'WITHDRAWAL' => 'Retrait',
      _ => isCredit ? 'Paiement reçu' : 'Virement envoyé',
    };
  }

  /// Lit une opération de l'API, en sachant à quel portefeuille appartient le relevé
  factory WalletOperation.fromApi(Map<String, dynamic> json, {required String walletId}) {
    return WalletOperation(
      id: json['id'] as String,
      type: json['type'] as String,
      amount: (json['amount'] as num).toInt(),
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      isCredit: json['toWalletId'] == walletId,
      reference: json['reference'] as String?,
      refundOfId: json['refundOfId'] as String?,
    );
  }
}
