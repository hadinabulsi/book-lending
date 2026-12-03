import 'dart:async';

import 'package:book_lending/core/charts.dart';
import 'package:book_lending/core/demo.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/core/ui.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});
  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  int days = 30;

  static const _palette = [
    AppColors.brown,
    AppColors.teal,
    AppColors.amber,
    AppColors.green,
    Color(0xFF7C6F64),
    Color(0xFFA16207),
  ];

  /// Largest five categories get their own colour, the rest are summed into "Other".
  List<ChartEntry> _topEntries(Map<String, int> m, String other) {
    final sorted = m.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final out = <ChartEntry>[
      for (var k = 0; k < sorted.length && k < 5; k++)
        ChartEntry(sorted[k].key, sorted[k].value, _palette[k]),
    ];
    final rest = sorted.skip(5).fold<int>(0, (a, e) => a + e.value);
    if (rest > 0) out.add(ChartEntry(other, rest, _palette[5]));
    return out;
  }

  Widget _card(
    BuildContext context,
    String title,
    IconData icon,
    List<ChartEntry> entries, {
    required bool donut,
    String? centerLabel,
  }) {
    final total = entries.fold<int>(0, (a, e) => a + e.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                tintedIcon(icon, AppColors.brown, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (total == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Text(
                    store.t(
                      'لا بيانات في هذه الفترة',
                      'No data in this period',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              )
            else ...[
              if (donut)
                Center(
                  child: DonutChart(entries, centerLabel: centerLabel ?? ''),
                )
              else
                BarChart(entries),
              const SizedBox(height: 14),
              chartLegend(entries),
            ],
          ],
        ),
      ),
    );
  }

  Future<Report> _fetch() {
    // Demo only: ?state=error / ?state=loading show those states for screenshots.
    final s = demoParams()['state'];
    if (s == 'error') return Future.error(Exception('demo'));
    if (s == 'loading') return Completer<Report>().future;
    return store.report(days);
  }

  late Future<Report> _f = _fetch();
  void _load() => setState(() {
    _f = _fetch();
  });

  String _ordersSig() =>
      store.orders.map((o) => '${o.id}:${o.status.name}:${o.paid}').join(',');
  late String _sig = _ordersSig();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final u = store.current;
    if (u == null) return const SizedBox.shrink();
    final sig = _ordersSig();
    if (sig != _sig) {
      _sig = sig;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    return FutureBuilder<Report>(
      future: _f,
      builder: (context, snap) {
        if (snap.hasError) {
          return errorState(store.errText(snap.error!), _load);
        }
        if (!snap.hasData) {
          return loadingState();
        }
        final r = snap.data!;
        final st = OrderStatus.values.asNameMap();
        String label(String s) => statusName(st[s] ?? OrderStatus.preparing);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 7, label: Text(t('7 أيام', '7 days'))),
                ButtonSegment(value: 30, label: Text(t('30 يوم', '30 days'))),
                ButtonSegment(value: 90, label: Text(t('90 يوم', '90 days'))),
              ],
              selected: {days},
              onSelectionChanged: (s) {
                days = s.first;
                _load();
              },
            ),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  statCard(
                    context,
                    Icons.receipt_long,
                    AppColors.brown,
                    '${r.orders}',
                    t('الطلبات', 'Orders'),
                  ),
                  const SizedBox(width: 10),
                  statCard(
                    context,
                    Icons.auto_stories,
                    AppColors.teal,
                    '${r.borrowed}',
                    t('الكتب المستعارة', 'Books borrowed'),
                  ),
                  if (u.isOwner) ...[
                    const SizedBox(width: 10),
                    statCard(
                      context,
                      Icons.warning_amber_rounded,
                      r.lowStock > 0 ? AppColors.amber : AppColors.green,
                      '${r.lowStock}',
                      t('مخزون منخفض', 'Low stock'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            _card(
              context,
              t('الكتب المستعارة حسب التصنيف', 'Books borrowed by category'),
              Icons.category_outlined,
              _topEntries(r.byCategory, t('أخرى', 'Other')),
              donut: false,
            ),
            const SizedBox(height: 14),
            _card(
              context,
              t('الطلبات حسب الحالة', 'Orders by status'),
              Icons.donut_small_outlined,
              [
                for (final e in r.byStatus.entries)
                  ChartEntry(
                    label(e.key),
                    e.value,
                    statusColor(st[e.key] ?? OrderStatus.preparing),
                  ),
              ],
              donut: true,
              centerLabel: t('طلب', 'orders'),
            ),
          ],
        );
      },
    );
  }
}
