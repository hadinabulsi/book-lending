import 'package:book_lending/core/theme.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

String catImage(String c) {
  final k = c.trim().toLowerCase();
  if (k == 'تاريخ' || k == 'history') return 'assets/img/cat_history.jpg';
  return 'assets/img/cat_default.jpg';
}

/// Empty or error message. With [icon] it shows a tinted icon, otherwise the illustration.
/// With [onRetry] it adds a retry button.
Widget emptyState(
  String text, {
  String? sub,
  IconData? icon,
  VoidCallback? onRetry,
}) => Center(
  child: SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null)
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppColors.brown.withValues(alpha: .08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 40, color: AppColors.brown),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Image.asset(
              'assets/img/empty.jpg',
              width: 120,
              height: 120,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
            height: 1.3,
          ),
        ),
        if (sub != null) ...[
          const SizedBox(height: 6),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
        ],
        if (onRetry != null) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(170, 48)),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 20),
            label: Text(store.t('إعادة المحاولة', 'Try again')),
          ),
        ],
      ],
    ),
  ),
);

/// Error state: cloud icon, the message and a retry button.
Widget errorState(String message, VoidCallback onRetry) => emptyState(
  store.t('تعذّر التحميل', 'Could not load'),
  sub: message,
  icon: Icons.cloud_off_outlined,
  onRetry: onRetry,
);

/// Centered loading indicator with a short label.
Widget loadingState([String? label]) => Center(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const CircularProgressIndicator(),
      const SizedBox(height: 14),
      Text(
        label ?? store.t('جارٍ التحميل…', 'Loading…'),
        style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
      ),
    ],
  ),
);

final cart = <OrderItem>[];

String fmt(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Local midnight of the server's (UTC) calendar day, [days] from today.
DateTime serverDay(int days) {
  final u = DateTime.now().toUtc();
  return DateTime(u.year, u.month, u.day + days);
}

String statusName(OrderStatus s) => switch (s) {
  OrderStatus.preparing => store.t('قيد التحضير', 'Preparing'),
  OrderStatus.sent => store.t('تم الإرسال', 'Sent'),
  OrderStatus.received => store.t('مستلمة', 'Received'),
  OrderStatus.returned => store.t('تمت الإعادة', 'Returned'),
  OrderStatus.cancelled => store.t('ملغى', 'Cancelled'),
  OrderStatus.rejected => store.t('مرفوض', 'Rejected'),
};
