# Coop Agricole : collectes hors connexion et paiement des producteurs

![CI](https://github.com/Martin-bourgeois/flutter-coop-agricole/actions/workflows/ci.yml/badge.svg)

![Collectes enregistrées dans l’application mobile](docs/screenshots/collectes-ios.png)

Application mobile **Flutter** pour les coopératives agricoles. L'agent de collecte enregistre les producteurs et les livraisons (maïs, soja, cajou, karité…) directement sur le terrain, **même sans réseau**. Les producteurs sont payés sur leur portefeuille électronique dès que la connexion revient.

L'app consomme l'API **[nestjs-wallet-api](https://github.com/Martin-bourgeois/nestjs-wallet-api)** : les deux projets forment une solution complète.

> Projet de démonstration écrit par [Martin Gandigbe](https://linkedin.com/in/martin-gandigbe), chef de projet d'un portefeuille électronique pour les filières agricoles au Bénin.

## Ce que montre ce projet

- **Hors connexion d'abord** : producteurs et collectes sont enregistrés sur le téléphone, puis envoyés à la synchronisation.
- **Paiement sans doublon** : chaque paiement utilise l'identifiant de la collecte comme clé d'idempotence (`Idempotency-Key`). Si la connexion coupe pendant l'envoi, le renvoi ne paie pas deux fois.
- **Erreurs distinguées** : une coupure réseau laisse la collecte en attente. Une erreur métier, comme un solde insuffisant, la passe « en échec » avec un bouton « Réessayer ».
- **Montants entiers en F CFA**, arrondis au franc.
- **Aucune dépendance lourde** : `http` et `shared_preferences` seulement, état géré avec `ChangeNotifier`.

## Démarrer

Prérequis : Flutter 3.24 ou plus récent.

```bash
flutter create . --platforms=android,ios   # génère les dossiers android/ et ios/
flutter pub get
flutter test
```

Les dossiers Android et iOS sont nécessaires pour lancer l'application comme
une app mobile. Un émulateur ou un appareil doit être disponible pour `flutter run`.

### Avec l'API de portefeuille

1. Lancez [nestjs-wallet-api](https://github.com/Martin-bourgeois/nestjs-wallet-api) avec `docker compose up --build`.
   L'API est disponible sur `http://localhost:3001`.
2. Créez le portefeuille de la coopérative et approvisionnez-le :

```bash
curl -X POST localhost:3001/wallets -H 'Content-Type: application/json' \
  -d '{"ownerName":"Coopérative de Djougou","phone":"+2290190000000"}'
curl -X POST localhost:3001/wallets/<ID_COOP>/deposits -H 'Content-Type: application/json' \
  -d '{"amount":5000000}'
```

3. Lancez l'application avec l'identifiant du portefeuille coopératif. L'adresse
   de l'API est choisie par défaut selon la cible : `localhost:3001` pour le Web
   et iOS Simulator, `10.0.2.2:3001` pour l'émulateur Android.

```bash
flutter run --dart-define=COOP_WALLET_ID=<ID_COOP> \
  --dart-define=WALLET_API_KEY=<CLE_CAISSE>
```

Un producteur doit avoir une identité vérifiée par la caisse avant de recevoir un paiement. Tant que ce n'est pas fait, la collecte passe en échec avec le motif renvoyé par l'API ; une fois la vérification faite, « Réessayer » la remet en file.

Pour afficher des données de démonstration locales (deux producteurs et deux
collectes en attente), ajoutez `--dart-define=DEMO_DATA=true`. Ces données sont
créées une seule fois si le stockage local est vide ; le bouton Synchroniser
les envoie ensuite à l'API.

Pour tester dans Chrome, l'API autorise l'origine de développement `localhost:8080` :

```bash
flutter run -d chrome --web-port=8080 \
  --dart-define=API_URL=http://localhost:3001 \
  --dart-define=COOP_WALLET_ID=<ID_COOP> \
  --dart-define=WALLET_API_KEY=<CLE_CAISSE>
```

Sur un téléphone physique, remplacez `API_URL` par l'adresse IP locale de votre
ordinateur (par exemple `http://192.168.1.20:3001`) et vérifiez que les deux
appareils sont sur le même réseau. Pour une mise en production, utilisez une
URL HTTPS.

## Organisation du code

```
lib/
├── main.dart                     configuration et lancement
├── models/                       Producer, Collection (+ JSON)
├── services/
│   ├── wallet_gateway.dart       appels HTTP à l'API de portefeuille
│   └── local_store.dart          stockage local (shared_preferences)
├── state/coop_state.dart         logique métier et synchronisation
└── screens/                      écrans : accueil, producteur, collecte
```

## Tests

```bash
flutter test
```

Les tests utilisent un faux serveur et un stockage en mémoire. Ils couvrent :

- le calcul des montants ;
- le fonctionnement hors connexion ;
- la synchronisation au retour du réseau ;
- l'idempotence des paiements ;
- le solde insuffisant suivi de « Réessayer » ;
- la persistance après redémarrage.

Le test de synchronisation réelle utilise l'API NestJS et un portefeuille de
coopération approvisionné. Avec l'API démarrée et un simulateur iOS booté :

```bash
flutter test integration_test/wallet_sync_test.dart \
  -d <ID_SIMULATEUR_IOS> \
  --dart-define=API_URL=http://localhost:3001 \
  --dart-define=COOP_WALLET_ID=<ID_COOP> \
  --dart-define=WALLET_API_KEY=<CLE_CAISSE>
```

Il crée un producteur, enregistre une collecte dans l'app, synchronise le
paiement et vérifie les soldes des deux portefeuilles auprès de l'API.

## Pistes d'évolution

- Synchronisation automatique au retour du réseau (`connectivity_plus`)
- Base locale SQLite (`drift`) pour de gros volumes
- Reçu SMS envoyé au producteur après paiement
- Authentification de l'agent de collecte

## Licence

MIT
