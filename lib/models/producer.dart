/// Producteur membre de la coopérative.
class Producer {
  Producer({
    required this.id,
    required this.name,
    required this.village,
    required this.phone,
    this.walletId,
  });

  final String id;
  final String name;
  final String village;

  /// Numéro au format international, ex. +2290197000000
  final String phone;

  /// Identifiant du portefeuille électronique, null tant qu'il n'est pas créé côté serveur.
  String? walletId;

  bool get hasWallet => walletId != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'village': village,
        'phone': phone,
        'walletId': walletId,
      };

  factory Producer.fromJson(Map<String, dynamic> json) => Producer(
        id: json['id'] as String,
        name: json['name'] as String,
        village: json['village'] as String,
        phone: json['phone'] as String,
        walletId: json['walletId'] as String?,
      );
}
