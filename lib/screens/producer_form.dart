import 'package:flutter/material.dart';

import '../state/coop_state.dart';

class ProducerForm extends StatefulWidget {
  const ProducerForm({super.key, required this.state});

  final CoopState state;

  @override
  State<ProducerForm> createState() => _ProducerFormState();
}

class _ProducerFormState extends State<ProducerForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _village = TextEditingController();
  final _phone = TextEditingController(text: '+229');
  bool _identityChecked = false;

  @override
  void dispose() {
    _name.dispose();
    _village.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_identityChecked) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Contrôlez la pièce d’identité avant d’enregistrer le producteur.'),
      ));
      return;
    }
    await widget.state.addProducer(
      name: _name.text,
      village: _village.text,
      phone: _phone.text,
      identityChecked: _identityChecked,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau producteur')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nom complet'),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v == null || v.trim().length < 2) ? 'Nom requis' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _village,
              decoration: const InputDecoration(labelText: 'Village / commune'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Village requis' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(
                labelText: 'Téléphone mobile money',
                helperText: 'Format international, ex. +2290197000000',
              ),
              keyboardType: TextInputType.phone,
              validator: (v) =>
                  RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(v?.trim() ?? '') ? null : 'Numéro invalide',
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _identityChecked,
              onChanged: (value) => setState(() => _identityChecked = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('Pièce d’identité contrôlée sur place'),
              subtitle: const Text('Le nom correspond à la pièce présentée par le producteur.'),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Enregistrer')),
          ],
        ),
      ),
    );
  }
}
