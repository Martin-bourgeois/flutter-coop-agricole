import 'package:flutter/material.dart';

import '../models/producer.dart';
import '../models/wallet_operation.dart';
import '../state/coop_state.dart';
import 'format.dart';

/// Relevé d'un producteur : toutes les opérations de son portefeuille, remboursements compris.
class StatementSheet extends StatefulWidget {
  const StatementSheet({super.key, required this.state, required this.producer});

  final CoopState state;
  final Producer producer;

  static Future<void> show(BuildContext context, CoopState state, Producer producer) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StatementSheet(state: state, producer: producer),
    );
  }

  @override
  State<StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<StatementSheet> {
  late Future<List<WalletOperation>> _operations = _load();

  Future<List<WalletOperation>> _load() => widget.state.statementFor(widget.producer);

  void _retry() => setState(() => _operations = _load());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.producer.name, style: theme.textTheme.titleLarge),
              Text(widget.producer.village, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              Flexible(
                child: FutureBuilder<List<WalletOperation>>(
                  future: _operations,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ));
                    }
                    if (snapshot.hasError) {
                      return _Unavailable(onRetry: _retry);
                    }
                    final operations = snapshot.data ?? const [];
                    if (operations.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          widget.producer.hasWallet
                              ? 'Aucune opération pour le moment.'
                              : 'Le portefeuille n’est pas encore créé.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: operations.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) => _OperationTile(operation: operations[i]),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperationTile extends StatelessWidget {
  const _OperationTile({required this.operation});

  final WalletOperation operation;

  @override
  Widget build(BuildContext context) {
    final color = operation.isRefund
        ? Colors.orange.shade800
        : (operation.isCredit ? Colors.green.shade700 : Theme.of(context).colorScheme.onSurface);
    final sign = operation.isCredit ? '+' : '−';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        operation.isRefund ? Icons.undo : (operation.isCredit ? Icons.call_received : Icons.call_made),
        color: color,
      ),
      title: Text(operation.label),
      subtitle: Text(
        [formatDate(operation.createdAt), if (operation.reference != null) operation.reference!].join(' · '),
      ),
      trailing: Text(
        '$sign ${formatXof(operation.amount)}',
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Relevé indisponible sans connexion.', textAlign: TextAlign.center),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    );
  }
}
