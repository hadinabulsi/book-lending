import 'dart:convert';
import 'dart:io';

import 'package:book_lending/app.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/data/api_client.dart';
import 'package:book_lending/features/admin/manage_page.dart';
import 'package:book_lending/features/auth/auth_page.dart';
import 'package:book_lending/features/books/books_page.dart';
import 'package:book_lending/features/notices/notices_page.dart';
import 'package:book_lending/features/orders/cart_page.dart';
import 'package:book_lending/features/orders/orders_tab.dart';
import 'package:book_lending/features/reports/reports_tab.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the fake server answers. Tests change these before pumping a screen.
class Fake {
  bool owner = false;
  bool failReports = false;
  bool hangReports = false;
  bool unauthorized = false;
  bool conflictUsers = false;
  Map<String, dynamic>? lastUserPatch; // body of the last PATCH /users/2
  List<Map<String, dynamic>> books = [];
  List<Map<String, dynamic>> orders = [];
  List<Map<String, dynamic>> notices = [];
  List<int> favorites = [];
  List<Map<String, dynamic>> users = [];
  Map<String, dynamic> report = {
    'orders': 0,
    'borrowed': 0,
    'lowStock': 0,
    'byCategory': <String, int>{},
    'byStatus': <String, int>{},
  };
}

http.Response _j(Object o, [int code = 200]) => http.Response(
  jsonEncode(o),
  code,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> book(int id, String title, {int qty = 3}) => {
  'id': id,
  'title': title,
  'category': 'Fiction',
  'author': 'Some Author',
  'quantity': qty,
  'price': 12000,
  'description': 'A short description.',
  'coverUrl': null,
};

Map<String, dynamic> order(int id, String status, {String title = 'Dune'}) => {
  'id': id,
  'userId': 2,
  'userName': 'هادي',
  'address': 'حلب - الجميلية',
  'payment': 'cash',
  'status': status,
  'paid': false,
  'createdAt': '2026-11-01 10:00:00',
  'items': [
    {
      'bookId': 1,
      'title': title,
      'category': 'Fiction',
      'author': 'Frank Herbert',
      'coverUrl': null,
      'returnDate': '2026-12-20',
    },
  ],
};

/// Fake server + mocked local storage + a signed-in [store]. Shared by [show]
/// and by tests that pump the whole [App].
Future<void> boot(WidgetTester tester, Fake f, {bool en = false}) async {
  tester.view.physicalSize = const Size(420, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final client = MockClient((req) async {
    if (f.unauthorized && req.url.path != '/auth/login') {
      return _j({'error': 'unauthorized', 'message': 'expired'}, 401);
    }
    // Status changes echo back the updated order and mutate the store, so a
    // later GET /orders sees the new status (like the real server would).
    if (req.method == 'PATCH' &&
        RegExp(r'^/orders/\d+/status$').hasMatch(req.url.path)) {
      final id = int.parse(req.url.path.split('/')[2]);
      final i = f.orders.indexWhere((o) => o['id'] == id);
      if (i == -1) return _j({'error': 'not_found', 'message': 'nope'}, 404);
      f.orders[i]['status'] =
          (jsonDecode(req.body) as Map<String, dynamic>)['status'];
      return _j({'order': f.orders[i]});
    }
    switch ('${req.method} ${req.url.path}') {
      case 'POST /auth/login':
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        if ((b['phone'] as String).isEmpty ||
            (b['password'] as String).isEmpty) {
          return _j({
            'error': 'unauthorized',
            'message': 'Wrong phone or password',
          }, 401);
        }
        return _j({
          'token': 't',
          'user': {
            'id': f.owner ? 1 : 2,
            'name': f.owner ? 'صاحب المكتبة' : 'هادي',
            'phone': '0988111222',
            'role': f.owner ? 'owner' : 'borrower',
            'active': true,
          },
        });
      case 'GET /books':
        return _j({'books': f.books});
      case 'GET /auth/me':
        return _j({
          'user': {
            'id': f.owner ? 1 : 2,
            'name': f.owner ? 'صاحب المكتبة' : 'هادي',
            'phone': '0988111222',
            'role': f.owner ? 'owner' : 'borrower',
            'active': true,
          },
        });
      case 'GET /categories':
        return _j({
          'categories': ['Fiction'],
        });
      case 'GET /orders':
        return _j({'orders': f.orders});
      case 'GET /notifications':
        return _j({'notifications': f.notices});
      case 'GET /favorites':
        return _j({
          'books': [
            for (final id in f.favorites) {'id': id},
          ],
        });
      case 'GET /users':
        return _j({'users': f.users});
      case 'PATCH /users/2':
        f.lastUserPatch = jsonDecode(req.body) as Map<String, dynamic>;
        // Disabling this account is the conflict; enabling it succeeds.
        if (f.conflictUsers && f.lastUserPatch!['active'] == false) {
          return _j({
            'error': 'self_lockout',
            'message': 'You cannot disable or demote yourself',
          }, 409);
        }
        return _j({'ok': true});
      case 'GET /reports/summary':
        if (f.failReports) return _j({'error': 'x', 'message': 'boom'}, 500);
        if (f.hangReports) {
          await Future<void>.delayed(const Duration(days: 1));
        }
        return _j({'report': f.report});
    }
    return _j({'error': 'not_found', 'message': 'nope'}, 404);
  });
  store = Store(
    client: ApiClient(client: client, baseUrl: 'http://localhost:3000'),
  );
  cart.clear();
  await tester.runAsync(() async {
    await store.load();
    await store.login('0988111222', 'demo1234');
  });
  if (en) store.ar = false;
}

/// Signs in against the fake server and pumps [screen] inside the app theme.
Future<void> show(
  WidgetTester tester,
  Fake f,
  Widget screen, {
  bool en = false,
  bool settle = true,
}) async {
  await boot(tester, f, en: en);
  await tester.pumpWidget(
    ListenableBuilder(
      listenable: store,
      builder: (_, _) => MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => Directionality(
          textDirection: store.ar ? TextDirection.rtl : TextDirection.ltr,
          child: w!,
        ),
        home: Scaffold(body: screen),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Load the app font so text is measured like on a device (the default test font is far wider).
Future<void> loadAppFont() async {
  final loader = FontLoader('Thmanyah Sans');
  for (final w in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('assets/fonts/thmanyahsans-$w.otf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFont);

  group('books tab', () {
    testWidgets('populated: lists books with price and stock', (t) async {
      final f = Fake()..books = [book(1, 'Dune'), book(2, 'Emma', qty: 0)];
      await show(t, f, const BooksTab());
      expect(find.text('Dune'), findsOneWidget);
      expect(find.text('Emma'), findsOneWidget);
      expect(find.textContaining('12000'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('empty catalogue shows the empty state', (t) async {
      await show(t, Fake(), const BooksTab());
      expect(find.text('لا نتائج'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('search narrows the list', (t) async {
      final f = Fake()..books = [book(1, 'Dune'), book(2, 'Emma')];
      await show(t, f, const BooksTab());
      await t.enterText(find.byType(TextField).first, 'emm');
      await t.pumpAndSettle();
      expect(find.text('Emma'), findsOneWidget);
      expect(find.text('Dune'), findsNothing);
    });

    testWidgets('English mode, long title does not overflow', (t) async {
      final f = Fake()..books = [book(1, 'A very long book title ' * 6)];
      await show(t, f, const BooksTab(), en: true);
      expect(t.takeException(), isNull);
    });

    testWidgets('stale data kept after a failed refresh shows the banner', (
      t,
    ) async {
      final f = Fake()..books = [book(1, 'Dune')];
      await show(t, f, const BooksTab());
      expect(find.text('قد تكون البيانات قديمة'), findsNothing);

      // A failed background poll keeps the old books but sets syncError.
      store.syncError = 'تعذر التحديث';
      store.cartChanged(); // ping the listeners without touching the cart
      await t.pumpAndSettle();
      expect(find.text('Dune'), findsOneWidget);
      expect(find.text('قد تكون البيانات قديمة'), findsOneWidget);

      // Retry refetches, clears syncError and hides the banner.
      await t.tap(find.text('إعادة المحاولة'));
      await t.pumpAndSettle();
      expect(find.text('قد تكون البيانات قديمة'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('favourites tab', () {
    testWidgets('empty', (t) async {
      await show(t, Fake()..books = [book(1, 'Dune')], const FavTab());
      expect(find.text('لا كتب مفضلة'), findsOneWidget);
    });
    testWidgets('populated', (t) async {
      final f = Fake()
        ..books = [book(1, 'Dune'), book(2, 'Emma')]
        ..favorites = [2];
      await show(t, f, const FavTab());
      expect(find.text('Emma'), findsOneWidget);
      expect(find.text('Dune'), findsNothing);
    });
  });

  group('orders tab', () {
    testWidgets('empty', (t) async {
      await show(t, Fake(), const OrdersTab());
      expect(find.text('لا طلبات'), findsOneWidget);
    });
    testWidgets('reader sees orders and can cancel a preparing one', (t) async {
      final f = Fake()
        ..orders = [order(2, 'preparing'), order(1, 'received', title: 'Emma')];
      await show(t, f, const OrdersTab());
      expect(find.text('Dune'), findsOneWidget);
      expect(find.text('Emma'), findsOneWidget);
      expect(find.text('قيد التحضير'), findsOneWidget);
      expect(find.text('إلغاء الطلب'), findsOneWidget);

      // Cancelling asks first; yes PATCHes the status and refreshes the list.
      await t.tap(find.text('إلغاء الطلب'));
      await t.pumpAndSettle();
      expect(find.text('إلغاء طلبك؟'), findsOneWidget);
      await t.tap(find.text('نعم'));
      await t.pumpAndSettle();
      expect(find.text('ملغى'), findsOneWidget);
      expect(find.text('إلغاء الطلب'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('owner sees action buttons per status', (t) async {
      final f = Fake()
        ..owner = true
        ..orders = [
          order(3, 'preparing'),
          order(2, 'sent', title: 'Emma'),
          order(1, 'returned', title: 'Ulysses'),
        ];
      await show(t, f, const OrdersTab(), en: true);
      expect(find.text('Mark returned'), findsOneWidget);
      expect(find.text('Returned'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('cart page', () {
    testWidgets('empty cart', (t) async {
      await show(t, Fake(), const CartPage());
      expect(find.byIcon(Icons.shopping_basket_outlined), findsWidgets);
      expect(t.takeException(), isNull);
    });
    testWidgets('with an item: shows address field and place button', (
      t,
    ) async {
      final f = Fake()..books = [book(1, 'Dune')];
      await show(t, f, const CartPage(), settle: false);
      cart.add(
        OrderItem(Book.fromJson(book(1, 'Dune')), DateTime(2026, 12, 30)),
      );
      await t.pumpWidget(
        MaterialApp(theme: buildTheme(), home: const CartPage()),
      );
      await t.pumpAndSettle();
      expect(find.text('Dune'), findsOneWidget);
      expect(find.text('الموقع / العنوان'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('إرسال الطلب'), findsOneWidget);
      // Empty address is refused with a message, nothing is sent.
      await t.tap(find.text('إرسال الطلب'));
      await t.pump();
      expect(find.text('أدخل العنوان'), findsOneWidget);
    });
  });

  group('notices page', () {
    testWidgets('empty', (t) async {
      await show(t, Fake(), const NoticesPage());
      expect(find.text('لا إشعارات'), findsOneWidget);
    });
    testWidgets('populated, both languages', (t) async {
      final f = Fake()
        ..notices = [
          {'id': 1, 'ar': 'تم إرسال طلبك', 'en': 'Your order was sent'},
        ];
      await show(t, f, const NoticesPage());
      expect(find.text('تم إرسال طلبك'), findsOneWidget);
      store.toggleLang();
      await t.pumpAndSettle();
      expect(find.text('Your order was sent'), findsOneWidget);
    });
  });

  group('reports tab', () {
    testWidgets('loading', (t) async {
      final f = Fake()
        ..owner = true
        ..hangReports = true;
      await show(t, f, const ReportsTab(), settle: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.pumpWidget(const SizedBox()); // drop the pending request
      await t.pump(const Duration(days: 2));
      expect(t.takeException(), isNull);
    });
    testWidgets('error with retry refetches the report', (t) async {
      final f = Fake()
        ..owner = true
        ..failReports = true;
      await show(t, f, const ReportsTab());
      expect(find.text('تعذّر التحميل'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);

      // The server recovers; retry must fetch and show the data.
      f.failReports = false;
      f.report = {
        'orders': 5,
        'borrowed': 2,
        'lowStock': 1,
        'byCategory': {'Fiction': 5},
        'byStatus': {'sent': 5},
      };
      await t.tap(find.text('إعادة المحاولة'));
      await t.pumpAndSettle();
      expect(find.text('تعذّر التحميل'), findsNothing);
      expect(find.text('Fiction'), findsOneWidget);
      expect(find.text('5'), findsWidgets);
      expect(t.takeException(), isNull);
    });
    testWidgets('empty period', (t) async {
      await show(t, Fake()..owner = true, const ReportsTab());
      expect(find.text('لا بيانات في هذه الفترة'), findsWidgets);
    });
    testWidgets('populated shows stats and legend', (t) async {
      final f = Fake()
        ..owner = true
        ..report = {
          'orders': 8,
          'borrowed': 11,
          'lowStock': 4,
          'byCategory': {'Fiction': 6, 'Science': 3, 'Fantasy': 2},
          'byStatus': {'sent': 3, 'returned': 5},
        };
      await show(t, f, const ReportsTab());
      expect(find.text('11'), findsWidgets);
      expect(find.text('Fiction'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('manage users page', () {
    testWidgets('populated', (t) async {
      final f = Fake()
        ..owner = true
        ..users = [
          {
            'id': 1,
            'name': 'صاحب المكتبة',
            'phone': '0999000000',
            'role': 'owner',
            'active': true,
            'orderCount': 0,
            'openLoans': 0,
          },
          {
            'id': 2,
            'name': 'Omar Haddad',
            'phone': '0966555111',
            'role': 'borrower',
            'active': false,
            'orderCount': 3,
            'openLoans': 1,
          },
        ];
      await show(t, f, const ManagePage());
      expect(find.text('Omar Haddad'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a 409 on disable is reported to the owner', (t) async {
      final f = Fake()
        ..owner = true
        ..conflictUsers = true
        ..users = [
          {
            'id': 1,
            'name': 'صاحب المكتبة',
            'phone': '0999000000',
            'role': 'owner',
            'active': true,
            'orderCount': 0,
            'openLoans': 0,
          },
          {
            'id': 2,
            'name': 'Omar Haddad',
            'phone': '0966555111',
            'role': 'borrower',
            'active': true,
            'orderCount': 3,
            'openLoans': 1,
          },
        ];
      await show(t, f, const ManagePage());
      final menu = find.descendant(
        of: find.widgetWithText(Card, 'Omar Haddad'),
        matching: find.byType(PopupMenuButton<String>),
      );
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(find.text('تعطيل الحساب'));
      await t.pumpAndSettle();
      // The action asks first; confirm it before the request goes out.
      await t.tap(find.text('نعم'));
      await t.pumpAndSettle();
      expect(f.lastUserPatch, {'active': false});
      expect(find.text('لا يمكنك تعطيل نفسك أو إنقاص صلاحيتك'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('login screen', () {
    testWidgets('rejects an empty submit and switches to sign-up', (t) async {
      await show(t, Fake(), const AuthPage());
      expect(find.byType(TextField), findsWidgets);

      // Empty fields go to the server, which rejects the login.
      await t.tap(find.text('دخول'));
      await t.pumpAndSettle();
      expect(find.text('بيانات الدخول خاطئة'), findsOneWidget);

      // The "Sign up" segment swaps in the name field and the create button.
      await t.tap(find.text('حساب جديد'));
      await t.pumpAndSettle();
      expect(find.text('الاسم'), findsOneWidget);
      expect(find.text('إنشاء الحساب'), findsOneWidget);
      expect(t.takeException(), isNull);

      store.toggleLang();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  group('home page', () {
    testWidgets('polls, refreshes the books, then a 401 returns to login', (
      t,
    ) async {
      final f = Fake()..books = [book(1, 'Dune')];
      await boot(t, f);
      await t.pumpWidget(const App());
      await t.pumpAndSettle();
      expect(find.text('Dune'), findsOneWidget);

      // The 30-second poll fetches the new catalogue.
      f.books = [book(2, 'Emma')];
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(find.text('Emma'), findsOneWidget);
      expect(find.text('Dune'), findsNothing);

      // Server now rejects our token: back to the auth screen with a notice.
      f.unauthorized = true;
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(find.text('دخول'), findsOneWidget);
      expect(find.text('انتهت الجلسة، سجّل الدخول من جديد'), findsOneWidget);
      expect(t.takeException(), isNull);

      // Let the snack bar finish so no timer outlives the unmount below.
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();

      // Unmounting disposes HomePage, so its poll timer must be cancelled.
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    });
  });
}
