import 'package:flutter/material.dart';

import '../models/collection.dart';
import '../state/coop_state.dart';
import 'format.dart';

/// Produits courants et prix indicatifs au kilo (modifiables à la saisie).
const products = <String, int>{
  'Maïs': 175,
  'Soja': 300,
  'Noix de cajou': 450,
  'Karité': 200,
  'Riz paddy': 160,
};

/// Saisie d'une collecte. Avec [collection], l'écran corrige une collecte non encore synchronisée.
class CollectionForm extends StatefulWidget {
  const CollectionForm({super.key, required this.state, this.collection});

  final CoopState state;
  final Collection? collection;

  @override
  State<CollectionForm> createState() => _CollectionFormState();
}

class _CollectionFormState extends State<CollectionForm> {
  final _formKey = GlobalKey<FormState>();
  late final bool _editing = widget.collection != null;
  late String _producerId =
      widget.collection?.producerId ?? widget.state.producers.first.id;
  late String _product = widget.collection?.product ?? products.keys.first;
  late final TextEditingController _quantity = TextEditingController(
      text: widget.collection == null
          ? ''
          : _formatKg(widget.collection!.quantityKg));
  late final TextEditingController _price = TextEditingController(
      text: '${widget.collection?.unitPrice ?? products.values.first}');

  int get _total {
    final q = double.tryParse(_quantity.text.replaceAll(',', '.')) ?? 0;
    final p = int.tryParse(_price.text) ?? 0;
    return (q * p).round();
  }

  static String _formatKg(double kg) =>
      kg % 1 == 0 ? kg.toInt().toString() : kg.toString();

  @override
  void dispose() {
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final quantityKg = double.parse(_quantity.text.replaceAll(',', '.'));
    final unitPrice = int.parse(_price.text);
    final existing = widget.collection;
    if (existing == null) {
      await widget.state.addCollection(
        producerId: _producerId,
        product: _product,
        quantityKg: quantityKg,
        unitPrice: unitPrice,
      );
    } else {
      await widget.state.updateCollection(
        existing,
        product: _product,
        quantityKg: quantityKg,
        unitPrice: unitPrice,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final productNames = [
      ...products.keys,
      if (!products.containsKey(_product)) _product,
    ];
    return Scaffold(
      appBar: AppBar(
          title: Text(_editing ? 'Modifier la collecte' : 'Nouvelle collecte')),
      body: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_editing)
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Producteur'),
                child: Text(widget.state.producerById(_producerId)?.name ??
                    'Producteur supprimé'),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _producerId,
                decoration: const InputDecoration(labelText: 'Producteur'),
                items: [
                  for (final p in widget.state.producers)
                    DropdownMenuItem(
                        value: p.id, child: Text('${p.name} (${p.village})')),
                ],
                onChanged: (v) => setState(() => _producerId = v!),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _product,
              decoration: const InputDecoration(labelText: 'Produit'),
              items: [
                for (final p in productNames)
                  DropdownMenuItem(value: p, child: Text(p))
              ],
              onChanged: (v) => setState(() {
                _product = v!;
                if (products[v] != null) _price.text = '${products[v]}';
              }),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _quantity,
              decoration: const InputDecoration(labelText: 'Quantité (kg)'),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) {
                final q = double.tryParse((v ?? '').replaceAll(',', '.'));
                return (q == null || q <= 0) ? 'Quantité invalide' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _price,
              decoration:
                  const InputDecoration(labelText: 'Prix au kg (F CFA)'),
              keyboardType: TextInputType.number,
              validator: (v) {
                final p = int.tryParse(v ?? '');
                return (p == null || p <= 0) ? 'Prix invalide' : null;
              },
            ),
            const SizedBox(height: 24),
            Text('Montant dû : ${formatXof(_total)}',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              _editing
                  ? 'La collecte n’est pas encore envoyée : vous pouvez la corriger jusqu’à la prochaine synchronisation.'
                  : 'La collecte est enregistrée sur le téléphone. Le paiement part à la prochaine synchronisation.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: Text(
                  _editing ? 'Enregistrer les corrections' : 'Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }
}
