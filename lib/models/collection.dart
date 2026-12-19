/// Statut de paiement d'une collecte.
enum PaymentStatus { pending, paid, failed }

/// Collecte : un producteur livre une quantité de produit à la coopérative.
class Collection {
  Collection({
    required this.id,
    required this.producerId,
    required this.product,
    required this.quantityKg,
    required this.unitPrice,
    required this.collectedAt,
    this.status = PaymentStatus.pending,
    this.transactionId,
    this.lastError,
  });

  final String id;
  final String producerId;
  final String product;
  final double quantityKg;

  /// Prix au kilo en francs CFA
  final int unitPrice;
  final DateTime collectedAt;

  PaymentStatus status;
  String? transactionId;
  String? lastError;

  /// Montant dû au producteur, arrondi au franc (XOF n'a pas de centimes).
  int get amount => (quantityKg * unitPrice).round();

  /// Copie avec les seuls champs de saisie modifiés ; identifiant, producteur, date et statut sont conservés.
  Collection copyWith({String? product, double? quantityKg, int? unitPrice}) =>
      Collection(
        id: id,
        producerId: producerId,
        product: product ?? this.product,
        quantityKg: quantityKg ?? this.quantityKg,
        unitPrice: unitPrice ?? this.unitPrice,
        collectedAt: collectedAt,
        status: status,
        transactionId: transactionId,
        lastError: lastError,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'producerId': producerId,
        'product': product,
        'quantityKg': quantityKg,
        'unitPrice': unitPrice,
        'collectedAt': collectedAt.toIso8601String(),
        'status': status.name,
        'transactionId': transactionId,
        'lastError': lastError,
      };

  factory Collection.fromJson(Map<String, dynamic> json) => Collection(
        id: json['id'] as String,
        producerId: json['producerId'] as String,
        product: json['product'] as String,
        quantityKg: (json['quantityKg'] as num).toDouble(),
        unitPrice: json['unitPrice'] as int,
        collectedAt: DateTime.parse(json['collectedAt'] as String),
        status: PaymentStatus.values.byName(json['status'] as String),
        transactionId: json['transactionId'] as String?,
        lastError: json['lastError'] as String?,
      );
}
