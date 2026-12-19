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

  /// Collectes gardées en attente parce que le producteur n'a pas encore été contrôlé.
  int awaitingIdentity;
  String? configurationError;

  /// true si la synchronisation s'est arrêtée faute de réseau (rien n'est perdu).
  bool offline;

  String get summary {
    if (configurationError != null) return configurationError!;
    if (offline && paid == 0 && walletsCreated == 0) {
      return 'Pas de connexion : les données sont conservées et seront envoyées plus tard.';
    }
    final parts = <String>[
      if (walletsCreated > 0) '$walletsCreated portefeuille(s) créé(s)',
      if (identitiesConfirmed > 0)
        '$identitiesConfirmed identité(s) confirmée(s)',
      if (paid > 0) '$paid paiement(s) effectué(s)',
      if (awaitingIdentity > 0)
        '$awaitingIdentity paiement(s) attendent le contrôle d’identité',
      if (failed > 0) '$failed paiement(s) en échec',
      if (offline) 'connexion perdue en cours de route',
    ];
    return parts.isEmpty ? 'Tout est à jour.' : '${parts.join(', ')}.';
  }
}
