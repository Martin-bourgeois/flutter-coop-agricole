import '../models/collection.dart';
import '../models/producer.dart';

/// Export de rapprochement : une ligne par collecte, pour comparer avec le relevé du portefeuille.
///
/// Format pensé pour les tableurs francophones : séparateur « ; », décimales avec une virgule,
/// montants entiers en F CFA. Les collectes sont classées de la plus ancienne à la plus récente.
String reconciliationCsv(List<Collection> collections, Map<String, Producer> producers) {
  final rows = <List<String>>[
    const [
      'date',
      'producteur',
      'village',
      'produit',
      'kg',
      'prix_unitaire_xof',
      'montant_xof',
      'statut',
      'reference_transaction',
      'derniere_erreur',
    ],
  ];

  final sorted = [...collections]..sort((a, b) => a.collectedAt.compareTo(b.collectedAt));
  for (final c in sorted) {
    final producer = producers[c.producerId];
    rows.add([
      _isoMinute(c.collectedAt),
      producer?.name ?? '(producteur inconnu)',
      producer?.village ?? '',
      c.product,
      _decimal(c.quantityKg),
      c.unitPrice.toString(),
      c.amount.toString(),
      _statusLabel(c.status),
      c.transactionId ?? '',
      c.lastError ?? '',
    ]);
  }

  return rows.map((row) => row.map(_escape).join(';')).join('\n');
}

String _statusLabel(PaymentStatus status) => switch (status) {
      PaymentStatus.pending => 'en attente',
      PaymentStatus.paid => 'payée',
      PaymentStatus.failed => 'en échec',
    };

String _isoMinute(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';

String _two(int n) => n.toString().padLeft(2, '0');

/// 125.5 -> "125,5" ; 100.0 -> "100"
String _decimal(double value) {
  final text = value == value.roundToDouble() ? value.round().toString() : value.toString();
  return text.replaceAll('.', ',');
}

/// Entoure de guillemets une valeur qui contient le séparateur, un guillemet ou un saut de ligne.
String _escape(String value) {
  if (value.contains(';') || value.contains('"') || value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
