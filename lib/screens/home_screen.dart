import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/collection.dart';
import '../models/producer.dart';
import '../services/reconciliation.dart';
import '../state/coop_state.dart';
import 'collection_form.dart';
import 'format.dart';
import 'producer_form.dart';
import 'statement_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state});

  final CoopState state;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  CoopState get state => widget.state;

  Future<void> _sync() async {
    final report = await state.sync();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(report.summary)));
  }

  void _showReconciliation() {
    final csv = reconciliationCsv(
      state.collections,
      {for (final p in state.producers) p.id: p},
    );
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rapprochement'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: SelectableText(csv, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Rapprochement copié dans le presse-papiers.')),
                );
              }
            },
            child: const Text('Copier'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    final page = _tab == 0 ? CollectionForm(state: state) : ProducerForm(state: state);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Coop Agricole'),
          actions: [
            IconButton(
              tooltip: 'Exporter le rapprochement',
              onPressed: state.collections.isEmpty ? null : _showReconciliation,
              icon: const Icon(Icons.table_view_outlined),
            ),
            IconButton(
              tooltip: 'Synchroniser',
              onPressed: state.syncing ? null : _sync,
              icon: state.syncing
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Badge(
                      isLabelVisible: state.pendingCollections.isNotEmpty,
                      label: Text('${state.pendingCollections.length}'),
                      child: const Icon(Icons.sync),
                    ),
            ),
          ],
        ),
        body: _tab == 0 ? _CollectionsTab(state: state) : _ProducersTab(state: state),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: (_tab == 0 && state.producers.isEmpty) ? null : _add,
          icon: const Icon(Icons.add),
          label: Text(_tab == 0 ? 'Collecte' : 'Producteur'),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Collectes'),
            NavigationDestination(icon: Icon(Icons.people_outline), label: 'Producteurs'),
          ],
        ),
      ),
    );
  }
}

class _CollectionsTab extends StatelessWidget {
  const _CollectionsTab({required this.state});

  final CoopState state;

  @override
  Widget build(BuildContext context) {
    if (state.producers.isEmpty) {
      return const _EmptyState(
        icon: Icons.people_outline,
        text: 'Ajoutez d’abord un producteur dans l’onglet « Producteurs ».',
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(child: _Total(label: 'À payer', amount: state.amountToPay, color: Colors.orange)),
              const SizedBox(width: 12),
              Expanded(child: _Total(label: 'Payé', amount: state.amountPaid, color: Colors.green)),
            ],
          ),
        ),
        Expanded(
          child: state.collections.isEmpty
              ? const _EmptyState(icon: Icons.inventory_2_outlined, text: 'Aucune collecte enregistrée.')
              : ListView.separated(
                  itemCount: state.collections.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final c = state.collections[i];
                    final producer = state.producerById(c.producerId);
                    return ListTile(
                      leading: _StatusIcon(status: c.status),
                      title: Text('${producer?.name ?? 'Producteur supprimé'} · ${c.product}'),
                      subtitle: Text(
                        '${c.quantityKg} kg × ${formatXof(c.unitPrice)} · ${formatDate(c.collectedAt)}'
                        '${c.lastError != null ? '\n${c.lastError}' : ''}',
                      ),
                      isThreeLine: c.lastError != null,
                      onTap: c.status == PaymentStatus.pending
                          ? () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => CollectionForm(state: state, collection: c)))
                          : null,
                      trailing: c.status == PaymentStatus.failed
                          ? TextButton(onPressed: () => state.retry(c), child: const Text('Réessayer'))
                          : Text(formatXof(c.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ProducersTab extends StatelessWidget {
  const _ProducersTab({required this.state});

  final CoopState state;

  @override
  Widget build(BuildContext context) {
    if (state.producers.isEmpty) {
      return const _EmptyState(icon: Icons.people_outline, text: 'Aucun producteur pour le moment.');
    }
    return ListView.separated(
      itemCount: state.producers.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final p = state.producers[i];
        return ListTile(
          leading: CircleAvatar(child: Text(p.name.isNotEmpty ? p.name[0].toUpperCase() : '?')),
          title: Text(p.name),
          subtitle: Text('${p.village} · ${p.phone}'),
          trailing: _WalletStatus(producer: p),
          onTap: () => StatementSheet.show(context, state, p),
        );
      },
    );
  }
}

/// État du producteur : portefeuille, contrôle d'identité, confirmation par la caisse
class _WalletStatus extends StatelessWidget {
  const _WalletStatus({required this.producer});

  final Producer producer;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String message) = !producer.hasWallet
        ? (Icons.cloud_upload_outlined, Colors.grey, 'Portefeuille créé à la prochaine synchronisation')
        : !producer.identityVerified
            ? (Icons.hourglass_top, Colors.orange, 'Identité à confirmer par la caisse')
            : (Icons.account_balance_wallet, Colors.green, 'Portefeuille vérifié et actif');
    return Tooltip(message: message, child: Icon(icon, color: color));
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.amount, required this.color});

  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(formatXof(amount),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      PaymentStatus.paid => const Icon(Icons.check_circle, color: Colors.green),
      PaymentStatus.failed => const Icon(Icons.error, color: Colors.red),
      PaymentStatus.pending => const Icon(Icons.schedule, color: Colors.orange),
    };
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
