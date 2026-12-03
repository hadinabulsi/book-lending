import 'dart:async';

import 'package:book_lending/core/demo.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/features/admin/manage_page.dart';
import 'package:book_lending/features/books/books_page.dart';
import 'package:book_lending/features/notices/notices_page.dart';
import 'package:book_lending/features/orders/cart_page.dart';
import 'package:book_lending/features/orders/orders_tab.dart';
import 'package:book_lending/features/reports/reports_tab.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = int.tryParse(demoParams()['tab'] ?? '') ?? 0;
  Timer? _poll;
  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(
      const Duration(seconds: 30),
      (_) => store.refresh(),
    ); // simple polling, no push server
    final p = demoParams()['push'];
    if (p != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final b = store.books.length > 2 ? store.books[2] : null;
        if (p == 'cart' && b != null) {
          cart.add(OrderItem(b, DateTime.now().add(const Duration(days: 14))));
        }
        final w = {
          'add': const AddBookPage(),
          if (b != null) 'edit': AddBookPage(editing: b),
          'notices': const NoticesPage(),
          'manage': const ManagePage(),
          'cart': const CartPage(),
          if (b != null) 'details': DetailsPage(b),
        }[p];
        if (w != null) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => w));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final u = store.current;
    if (u == null) return const SizedBox.shrink();
    final pages = <Widget>[
      const BooksTab(),
      const OrdersTab(),
      if (!u.isOwner) const FavTab(),
      const ReportsTab(),
    ];
    final titles = [
      t('الكتب', 'Books'),
      t('الطلبات', 'Orders'),
      if (!u.isOwner) t('المفضلة', 'Favorites'),
      t('التقارير', 'Reports'),
    ];
    final dests = <NavigationDestination>[
      NavigationDestination(
        icon: const Icon(Icons.auto_stories_outlined),
        selectedIcon: const Icon(Icons.auto_stories),
        label: t('الكتب', 'Books'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.receipt_long_outlined),
        selectedIcon: const Icon(Icons.receipt_long),
        label: t('الطلبات', 'Orders'),
      ),
      if (!u.isOwner)
        NavigationDestination(
          icon: const Icon(Icons.favorite_border),
          selectedIcon: const Icon(Icons.favorite),
          label: t('المفضلة', 'Favorites'),
        ),
      NavigationDestination(
        icon: const Icon(Icons.insights_outlined),
        selectedIcon: const Icon(Icons.insights),
        label: t('التقارير', 'Reports'),
      ),
    ];
    // A demo tab (or a role change) can outrange the page list; reset it after
    // the frame instead of mutating state during build.
    if (tab >= pages.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && tab != 0) setState(() => tab = 0);
      });
    }
    final idx = tab < pages.length ? tab : 0;
    final nCount = store.unseenNotices;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: 20,
        title: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.brown.withValues(alpha: .12),
              child: Text(
                u.name.characters.first,
                style: const TextStyle(
                  color: AppColors.brown,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    u.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${u.isOwner ? t('مالك المكتبة', 'Library owner') : t('قارئ', 'Reader')}  ·  ${titles[idx]}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (u.isOwner)
            IconButton(
              tooltip: t('المستخدمون', 'Users'),
              icon: const Icon(Icons.group_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ManagePage()),
              ),
            ),
          IconButton(
            tooltip: t('الإشعارات', 'Notifications'),
            icon: Badge(
              isLabelVisible: nCount > 0,
              label: Text('$nCount'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NoticesPage()),
            ),
          ),
          IconButton(
            tooltip: t('اللغة', 'Language'),
            icon: const Icon(Icons.translate),
            onPressed: store.toggleLang,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: t('خروج', 'Logout'),
            onPressed: store.logout,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: pages[idx],
      floatingActionButton: idx == 0 && u.isOwner
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddBookPage()),
              ),
              icon: const Icon(Icons.add),
              label: Text(t('إضافة كتاب', 'Add book')),
            )
          : (idx == 0
                ? FloatingActionButton.extended(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CartPage()),
                    ),
                    icon: Badge(
                      isLabelVisible: cart.isNotEmpty,
                      label: Text('${cart.length}'),
                      child: const Icon(Icons.shopping_basket_outlined),
                    ),
                    label: Text(t('السلة', 'Cart')),
                  )
                : null),
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: dests,
      ),
    );
  }
}
