import 'dart:convert';

import 'package:http/http.dart' as http;

/// Erreur métier renvoyée par l'API (solde insuffisant, données invalides…).
/// À la différence d'une coupure réseau, elle ne sera pas résolue en réessayant.
class WalletApiException implements Exception {
  WalletApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Contrat avec l'API de portefeuille (projet nestjs-wallet-api).
abstract class WalletGateway {
  /// Crée un portefeuille et renvoie son identifiant.
  Future<String> createWallet({required String ownerName, required String phone});

  /// Transfère [amount] XOF et renvoie l'identifiant de la transaction.
  /// [idempotencyKey] garantit qu'un renvoi après coupure réseau ne paie pas deux fois.
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  });
}

class HttpWalletGateway implements WalletGateway {
  HttpWalletGateway({required this.baseUrl, required this.apiKey, http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;

  /// Clé API de l'application (rôle treasurer côté API), envoyée dans X-Api-Key.
  final String apiKey;
  final http.Client _client;

  static const _timeout = Duration(seconds: 15);

  @override
  Future<String> createWallet({required String ownerName, required String phone}) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/wallets'),
          headers: {'Content-Type': 'application/json', 'X-Api-Key': apiKey},
          body: jsonEncode({'ownerName': ownerName, 'phone': phone}),
        )
        .timeout(_timeout);
    return _idFrom(response);
  }

  @override
  Future<String> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String idempotencyKey,
    String? reference,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/transfers'),
          headers: {
            'Content-Type': 'application/json',
            'X-Api-Key': apiKey,
            'Idempotency-Key': idempotencyKey,
          },
          body: jsonEncode({
            'fromWalletId': fromWalletId,
            'toWalletId': toWalletId,
            'amount': amount,
            if (reference != null) 'reference': reference,
          }),
        )
        .timeout(_timeout);
    return _idFrom(response);
  }

  String _idFrom(http.Response response) {
    final body = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body['id'] as String;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw WalletApiException(
        response.statusCode,
        'Clé API refusée par le serveur : vérifiez WALLET_API_KEY.',
      );
    }
    final message = body['message'];
    throw WalletApiException(
      response.statusCode,
      message is List ? message.join(', ') : (message?.toString() ?? 'Erreur ${response.statusCode}'),
    );
  }
}
