import 'package:book_lending/core/bidi.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/core/ui.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _act(BuildContext c, Future<String?> f) async {
  final msg = ScaffoldMessenger.of(c);
  final err = await f;
  if (err != null) msg.showSnackBar(SnackBar(content: Text(err)));
}

/// Asks "are you sure?" first and runs [f] only if the user says yes.
Future<void> _confirm(
  BuildContext c,
  String question,
  Future<String?> Function() f,
) async {
  if (await confirmDialog(c, question) && c.mounted) await _act(c, f());
}

class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final u = store.current;
    if (u == null) return const SizedBox.shrink();
    final list = store.orders; // the server already returns only this user's orders (all for the owner)
    if (list.isEmpty) {
      return store.syncError != null
          ? errorState(store.syncError!, store.refresh)
          : emptyState(
              t('لا طلبات', 'No orders'),
              sub: t('ستظهر الطلبات هنا', 'Orders will appear here'),
              icon: Icons.receipt_long_outlined,
            );
    }
    final items = ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: list.length + (store.ordersHasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, k) {
        if (k == list.length) {
          return OutlinedButton.icon(
            icon: const Icon(Icons.expand_more, size: 18),
            onPressed: () => _act(context, store.loadMoreOrders()),
            label: Text(t('عرض المزيد', 'Load more')),
          );
        }
        final o = list[k];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    tintedIcon(Icons.receipt_long, AppColors.brown, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t('طلب', 'Order')} #${o.id}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            '${u.isOwner ? '${o.user.name}  ·  ' : ''}${fmt(o.created)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    statusChip(o.status),
                  ],
                ),
                const SizedBox(height: 12),
                for (final i in o.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        bookCover(i.book, w: 36, radius: 8),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              dataText(
                                i.book.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                '${t('إرجاع', 'Return')} ${fmt(i.returnDate)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                infoRow(
                  context,
                  Icons.location_on_outlined,
                  t('العنوان', 'Address'),
                  o.address,
                ),
                infoRow(
                  context,
                  Icons.payments_outlined,
                  t('الدفع', 'Payment'),
                  '${o.payment == 'cash' ? t('نقداً عند الاستلام', 'Cash on delivery') : t('حوالة', 'Money transfer')}  ·  ${o.paid ? t('مدفوع', 'Paid') : t('غير مدفوع', 'Unpaid')}',
                  valueColor: o.paid ? AppColors.green : AppColors.amber,
                  bold: true,
                ),
                if (u.isOwner) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (o.status == OrderStatus.preparing) ...[
                        FilledButton.icon(
                          icon: const Icon(
                            Icons.local_shipping_outlined,
                            size: 18,
                          ),
                          onPressed: () => _act(
                            context,
                            store.setStatus(o, OrderStatus.sent),
                          ),
                          label: Text(t('تم الإرسال', 'Mark sent')),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.block, size: 18),
                          onPressed: () => _confirm(
                            context,
                            t('رفض هذا الطلب؟', 'Reject this order?'),
                            () => store.setStatus(o, OrderStatus.rejected),
                          ),
                          label: Text(t('رفض', 'Reject')),
                        ),
                      ],
                      if (o.status == OrderStatus.sent ||
                          o.status == OrderStatus.received)
                        FilledButton.icon(
                          icon: const Icon(
                            Icons.assignment_return_outlined,
                            size: 18,
                          ),
                          onPressed: () => _confirm(
                            context,
                            t(
                              'تأكيد إرجاع الطلب؟',
                              'Mark this order returned?',
                            ),
                            () => store.setStatus(o, OrderStatus.returned),
                          ),
                          label: Text(t('تم الإرجاع', 'Mark returned')),
                        ),
                      if (o.status == OrderStatus.sent)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.cancel_outlined, size: 18),
                          onPressed: () => _confirm(
                            context,
                            t(
                              'إلغاء الطلب وإعادة الكتب للمخزون؟',
                              'Cancel the order and restock the books?',
                            ),
                            () => store.setStatus(o, OrderStatus.cancelled),
                          ),
                          label: Text(t('إلغاء', 'Cancel')),
                        ),
                    ],
                  ),
                  if (o.status != OrderStatus.cancelled &&
                      o.status != OrderStatus.rejected)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: o.paid,
                      onChanged: (v) => _act(context, store.setPaid(o, v)),
                      title: Text(
                        o.paid ? t('مدفوع', 'Paid') : t('غير مدفوع', 'Unpaid'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ] else if (o.status == OrderStatus.preparing) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    onPressed: () => _confirm(
                      context,
                      t('إلغاء طلبك؟', 'Cancel your order?'),
                      () => store.setStatus(o, OrderStatus.cancelled),
                    ),
                    label: Text(t('إلغاء الطلب', 'Cancel order')),
                  ),
                ] else if (o.status == OrderStatus.sent) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    onPressed: () =>
                        _act(context, store.setStatus(o, OrderStatus.received)),
                    label: Text(t('تأكيد الاستلام', 'Mark received')),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    return Column(
      children: [
        if (store.syncError != null) syncBanner(),
        Expanded(child: items),
      ],
    );
  }
}
