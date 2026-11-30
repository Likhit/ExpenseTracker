import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../providers/ledger_provider.dart';
import '../../../providers/transactions_filter_provider.dart';
import '../../../services/query/ledger_query.dart';
import '../../../services/query/ledger_stats.dart';
import '../../widgets/transaction_filter_bar.dart';

/// Frame of every report: the filter bar all reports share, over the live
/// result of a query built from that filter.
class ReportScaffold extends ConsumerWidget {
  final String title;

  /// Whether the report can be narrowed to categories.
  final bool showCategories;
  final LedgerQuery Function(TransactionsFilter filter) query;

  /// The report's sections, or empty when there is nothing to show.
  final List<Widget> Function(
      BuildContext context, TransactionsFilter filter, QueryResult result) body;

  const ReportScaffold({
    required this.title,
    this.showCategories = true,
    required this.query,
    required this.body,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(reportFilterStateProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: TransactionsFilterBar(
            filter: filter,
            onChanged: ref.read(reportFilterStateProvider.notifier).set,
            showTypes: false,
            showCategories: showCategories,
          ),
        ),
      ),
      body: ref.watch(ledgerQueryProvider(query(filter))).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Failed to load: $e')),
            data: (result) {
              final sections = body(context, filter, result);
              return sections.isEmpty
                  ? const Center(child: Text('Nothing to show.'))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: sections,
                    );
            },
          ),
    );
  }
}
