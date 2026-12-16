import 'package:coop_agricole/models/collection.dart';
import 'package:coop_agricole/models/producer.dart';
import 'package:coop_agricole/services/reconciliation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final producers = {
    'p1': Producer(id: 'p1', name: 'Awa Dossou', village: 'Djougou', phone: '+2290197000001'),
    'p2': Producer(id: 'p2', name: 'Koffi "KK" Mensah', village: 'Natitingou', phone: '+2290197000002'),
  };

  test('exporte une ligne par collecte, classée par date, avec statut et montant', () {
    final collections = [
      Collection(
        id: 'c2',
        producerId: 'p2',
        product: 'Maïs',
        quantityKg: 125.5,
        unitPrice: 175,
        collectedAt: DateTime(2026, 12, 10, 9, 30),
        status: PaymentStatus.failed,
        lastError: 'Solde insuffisant',
      ),
      Collection(
        id: 'c1',
        producerId: 'p1',
        product: 'Soja',
        quantityKg: 65,
        unitPrice: 300,
        collectedAt: DateTime(2026, 12, 9, 14, 5),
        status: PaymentStatus.paid,
        transactionId: 'tx-42',
      ),
    ];

    final lines = reconciliationCsv(collections, producers).split('\n');

    expect(lines, [
      'date;producteur;village;produit;kg;prix_unitaire_xof;montant_xof;statut;reference_transaction;derniere_erreur',
      '2026-12-09 14:05;Awa Dossou;Djougou;Soja;65;300;19500;payée;tx-42;',
      '2026-12-10 09:30;"Koffi ""KK"" Mensah";Natitingou;Maïs;125,5;175;21963;en échec;;Solde insuffisant',
    ]);
  });

  test('signale un producteur absent de la liste sans planter', () {
    final csv = reconciliationCsv(
      [
        Collection(
          id: 'c3',
          producerId: 'inconnu',
          product: 'Cacao',
          quantityKg: 10,
          unitPrice: 1000,
          collectedAt: DateTime(2026, 12, 11),
        ),
      ],
      producers,
    );
    expect(csv.split('\n').last, startsWith('2026-12-11 00:00;(producteur inconnu);;Cacao;10;1000;10000;en attente;;'));
  });
}
