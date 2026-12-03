import 'package:book_lending/core/bidi.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/core/ui.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final addr = TextEditingController();
  String pay = 'cash';
  bool placing = false;

  @override
  void dispose() {
    addr.dispose();
    super.dispose();
  }

  Widget _payOption(String v, IconData icon, String label) {
    final sel = pay == v;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => pay = v),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            color: sel
                ? AppColors.brown.withValues(alpha: .08)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: sel ? AppColors.brown : AppColors.line,
              width: sel ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: sel ? AppColors.brown : AppColors.muted),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: sel ? AppColors.brown : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    return Scaffold(
      appBar: AppBar(title: Text(t('السلة', 'Cart'))),
      body: cart.isEmpty
          ? emptyState(
              t('السلة فارغة', 'Your cart is empty'),
              sub: t(
                'أضف كتباً من قائمة الكتب',
                'Add books from the catalogue',
              ),
              icon: Icons.shopping_basket_outlined,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                for (final i in cart)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            bookCover(i.book, w: 54, radius: 10),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  dataText(
                                    i.book.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () async {
                                      final first = serverDay(1);
                                      final last = serverDay(120);
                                      // A stale cart may hold a date outside the
                                      // allowed range; showDatePicker asserts on it.
                                      var initial = i.returnDate;
                                      if (initial.isBefore(first)) {
                                        initial = first;
                                      }
                                      if (initial.isAfter(last)) {
                                        initial = last;
                                      }
                                      final d = await showDatePicker(
                                        context: context,
                                        initialDate: initial,
                                        firstDate: first,
                                        lastDate: last,
                                      );
                                      if (d != null) {
                                        setState(() => i.returnDate = d);
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.event,
                                          size: 16,
                                          color: AppColors.brown,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${t('الإرجاع', 'Return')}: ${fmt(i.returnDate)}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.brown,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: t('حذف', 'Remove'),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.red,
                              ),
                              onPressed: () {
                                setState(() => cart.remove(i));
                                store.cartChanged();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                sectionTitle(
                  context,
                  Icons.local_shipping_outlined,
                  t('التوصيل', 'Delivery'),
                ),
                TextField(
                  controller: addr,
                  decoration: InputDecoration(
                    labelText: t('الموقع / العنوان', 'Location / address'),
                    prefixIcon: const Icon(Icons.location_on_outlined),
                  ),
                ),
                sectionTitle(
                  context,
                  Icons.payments_outlined,
                  t('معلومات الدفع', 'Payment info'),
                ),
                Row(
                  children: [
                    _payOption(
                      'cash',
                      Icons.payments_outlined,
                      t('نقداً عند الاستلام', 'Cash on delivery'),
                    ),
                    const SizedBox(width: 10),
                    _payOption(
                      'transfer',
                      Icons.swap_horiz,
                      t('حوالة', 'Money transfer'),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.brown.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        t('عدد الكتب', 'Books'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        '${cart.length}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppColors.brown,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.send_rounded, size: 18),
                  onPressed: placing
                      ? null
                      : () async {
                          if (placing) return;
                          final nav = Navigator.of(context);
                          final msg = ScaffoldMessenger.of(context);
                          if (addr.text.trim().length < 3) {
                            msg.showSnackBar(
                              SnackBar(
                                content: Text(
                                  t('أدخل العنوان', 'Enter address'),
                                ),
                              ),
                            );
                            return;
                          }
                          setState(() => placing = true);
                          final err = await store.place(
                            List.of(cart),
                            addr.text.trim(),
                            pay,
                          );
                          if (!mounted) return;
                          setState(() => placing = false);
                          if (err != null) {
                            msg.showSnackBar(SnackBar(content: Text(err)));
                            return;
                          }
                          msg.showSnackBar(
                            SnackBar(
                              content: Text(
                                t('تم إرسال الطلب', 'Order placed'),
                              ),
                            ),
                          );
                          nav.pop();
                        },
                  label: Text(t('إرسال الطلب', 'Place order')),
                ),
              ],
            ),
    );
  }
}
