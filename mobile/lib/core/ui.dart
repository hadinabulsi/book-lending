import 'package:book_lending/core/bidi.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

/// Shared building blocks for the redesigned UI.

/// Rounded section header with an optional icon.
Widget sectionTitle(BuildContext context, IconData icon, String text) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(
        children: [
          tintedIcon(icon, AppColors.brown, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
        ],
      ),
    );

/// Small icon in a tinted rounded square.
Widget tintedIcon(IconData icon, Color color, {double size = 20}) => Container(
  width: size + 16,
  height: size + 16,
  decoration: BoxDecoration(
    color: color.withValues(alpha: .1),
    borderRadius: BorderRadius.circular(10),
  ),
  child: Icon(icon, color: color, size: size),
);

/// Book cover: the Open Library image when the book has one, else a category picture.
Widget bookCover(Book b, {double w = 56, double radius = 10}) {
  final h = w * 4 / 3;
  final fallback = Image.asset(
    catImage(b.category),
    width: w,
    height: h,
    fit: BoxFit.cover,
  );
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .12),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: w,
        height: h,
        color: AppColors.cream,
        child: b.coverUrl == null
            ? fallback
            : Image.network(
                b.coverUrl!,
                width: w,
                height: h,
                fit: BoxFit.cover,
                // Decode near the display size: 3x covers the largest device pixel ratio.
                cacheWidth: (w * 3).round(),
                cacheHeight: (h * 3).round(),
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (_, child, p) => p == null ? child : fallback,
              ),
      ),
    ),
  );
}

Color qtyColor(int qty) =>
    qty <= 0 ? AppColors.red : (qty <= 1 ? AppColors.amber : AppColors.green);

/// Availability pill: colored dot + label.
Widget qtyPill(String label, int qty) {
  final c = qtyColor(qty);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: c,
          ),
        ),
      ],
    ),
  );
}

/// Category tag, tonal brown.
Widget tagChip(String text) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
  decoration: BoxDecoration(
    color: AppColors.brown.withValues(alpha: .08),
    borderRadius: BorderRadius.circular(999),
  ),
  child: dataText(
    text,
    style: const TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: AppColors.brown,
    ),
  ),
);

/// Colour for an order status, shared by the status chip and the reports chart.
Color statusColor(OrderStatus s) => switch (s) {
  OrderStatus.preparing => AppColors.amber,
  OrderStatus.sent => AppColors.teal,
  OrderStatus.received => AppColors.green,
  OrderStatus.returned => AppColors.brown,
  OrderStatus.cancelled => AppColors.muted,
  OrderStatus.rejected => AppColors.red,
};

/// Colored order-status chip.
Widget statusChip(OrderStatus s) {
  final color = statusColor(s);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      statusName(s),
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

/// Icon + label + value row used on details and orders.
Widget infoRow(
  BuildContext context,
  IconData icon,
  String label,
  String value, {
  Color? valueColor,
  bool bold = false,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Row(
    children: [
      Icon(icon, size: 17, color: AppColors.muted),
      const SizedBox(width: 8),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(width: 6),
      Expanded(
        child: dataText(
          value,
          textAlign: TextAlign.end,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: valueColor ?? AppColors.ink,
          ),
        ),
      ),
    ],
  ),
);

/// Stat card for the reports dashboard.
Widget statCard(
  BuildContext context,
  IconData icon,
  Color color,
  String value,
  String label,
) => Expanded(
  child: Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          tintedIcon(icon, color),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  ),
);

/// Compact one-line warning above a list whose last refresh failed and kept old data.
Widget syncBanner() => Container(
  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
  padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
  decoration: BoxDecoration(
    color: AppColors.amber.withValues(alpha: .12),
    borderRadius: BorderRadius.circular(12),
  ),
  child: Row(
    children: [
      const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.amber),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          store.t('قد تكون البيانات قديمة', 'Data may be out of date'),
          style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
        ),
      ),
      TextButton(
        onPressed: store.refresh,
        child: Text(store.t('إعادة المحاولة', 'Retry')),
      ),
    ],
  ),
);

/// Yes/no alert. Returns true only when the user confirms.
Future<bool> confirmDialog(BuildContext context, String question) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      content: Text(question),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: Text(store.t('لا', 'No')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: Text(store.t('نعم', 'Yes')),
        ),
      ],
    ),
  );
  return ok == true;
}
