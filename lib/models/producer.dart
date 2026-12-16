/// Producteur membre de la coopérative.
class Producer {
  Producer({
    required this.id,
    required this.name,
    required this.village,
    required this.phone,
    this.walletId,
    this.identityChecked = false,
    this.identityVerified = false,
  });

  final String id;
  final String name;
  final String village;

  /// Numéro au format international, ex. +2290197000000
  final String phone;

  /// Identifiant du portefeuille électronique, null tant qu'il n'est pas créé côté serveur.
  String? walletId;

  /// L'agent a vu la pièce d'identité du producteur sur place (saisie de terrain).
  final bool identityChecked;

  /// La caisse a confirmé le titulaire auprès de l'API : le portefeuille peut recevoir un paiement.
  bool identityVerified;

  bool get hasWallet => walletId != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'village': village,
        'phone': phone,
        'walletId': walletId,
        'identityChecked': identityChecked,
        'identityVerified': identityVerified,
      };

  factory Producer.fromJson(Map<String, dynamic> json) => Producer(
        id: json['id'] as String,
        name: json['name'] as String,
        village: json['village'] as String,
        phone: json['phone'] as String,
        walletId: json['walletId'] as String?,
        identityChecked: json['identityChecked'] as bool? ?? false,
        identityVerified: json['identityVerified'] as bool? ?? false,
      );
}
