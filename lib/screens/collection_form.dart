import 'package:flutter/material.dart';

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

class CollectionForm extends StatefulWidget {
  const CollectionForm({super.key, required this.state});

  final CoopState state;

  @override
  State<CollectionForm> createState() => _CollectionFormState();
}

class _CollectionFormState extends State<CollectionForm> {
  final _formKey = GlobalKey<FormState>();
  late String _producerId = widget.state.producers.first.id;
  String _product = products.keys.first;
  final _quantity = TextEditingController();
  final _price = TextEditingController(text: '${products.values.first}');

  int get _total {
    final q = double.tryParse(_quantity.text.replaceAll(',', '.')) ?? 0;
    final p = int.tryParse(_price.text) ?? 0;
    return (q * p).round();
  }

  @override
  void dispose() {
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.state.addCollection(
      producerId: _producerId,
      product: _product,
      quantityKg: double.parse(_quantity.text.replaceAll(',', '.')),
      unitPrice: int.parse(_price.text),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle collecte')),
      body: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _producerId,
              decoration: const InputDecoration(labelText: 'Producteur'),
              items: [
                for (final p in widget.state.producers)
                  DropdownMenuItem(value: p.id, child: Text('${p.name} (${p.village})')),
              ],
              onChanged: (v) => setState(() => _producerId = v!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _product,
              decoration: const InputDecoration(labelText: 'Produit'),
              items: [for (final p in products.keys) DropdownMenuItem(value: p, child: Text(p))],
              onChanged: (v) => setState(() {
                _product = v!;
                _price.text = '${products[v]}';
              }),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _quantity,
              decoration: const InputDecoration(labelText: 'Quantité (kg)'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (v) {
                final q = double.tryParse((v ?? '').replaceAll(',', '.'));
                return (q == null || q <= 0) ? 'Quantité invalide' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _price,
              decoration: const InputDecoration(labelText: 'Prix au kg (F CFA)'),
              keyboardType: TextInputType.number,
              validator: (v) {
                final p = int.tryParse(v ?? '');
                return (p == null || p <= 0) ? 'Prix invalide' : null;
              },
            ),
            const SizedBox(height: 24),
            Text('Montant dû : ${formatXof(_total)}',
                style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text(
              'La collecte est enregistrée sur le téléphone. Le paiement part à la prochaine synchronisation.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Enregistrer')),
          ],
        ),
      ),
    );
  }
}
