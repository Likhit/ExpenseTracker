import 'package:material_ui/material_ui.dart';

import 'balances_report_screen.dart';
import 'income_expense_report_screen.dart';
import 'net_worth_report_screen.dart';
import 'spending_report_screen.dart';

/// Hub listing every report.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: const [
            _ReportCard(
              icon: Icons.donut_small_outlined,
              title: 'Spending by category',
              subtitle: 'Where the money goes, down to the transactions',
              builder: SpendingReportScreen.new,
            ),
            _ReportCard(
              icon: Icons.bar_chart,
              title: 'Income vs expenses',
              subtitle: 'What comes in and goes out, by month or week',
              builder: IncomeExpenseReportScreen.new,
            ),
            _ReportCard(
              icon: Icons.show_chart,
              title: 'Net worth trend',
              subtitle: 'What you own minus what you owe, over time',
              builder: NetWorthReportScreen.new,
            ),
            _ReportCard(
              icon: Icons.account_balance_outlined,
              title: 'Account balances',
              subtitle: 'What every account holds, today or on a date',
              builder: BalancesReportScreen.new,
            ),
          ],
        ),
      );
}

class _ReportCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() builder;

  const _ReportCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => builder())),
        ),
      );
}
