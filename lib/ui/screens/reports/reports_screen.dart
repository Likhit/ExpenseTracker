import 'package:material_ui/material_ui.dart';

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
