import 'dart:convert';

import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/data/api_client.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object o, [int code = 200]) => http.Response(
  jsonEncode(o),
  code,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// A server-shaped order JSON built from the POST body, so `Order.fromJson`
/// accepts it and the order list can echo it back.
Map<String, dynamic> _orderJson(int id, Map<String, dynamic> body) => {
  'id': id,
  'userId': 2,
  'userName': 'هادي',
  'address': body['address'],
  'payment': body['payment'],
  'status': 'preparing',
  'paid': false,
  'createdAt': '2026-12-01 10:00:00',
  'items': [
    for (final i in (body['items'] as List))
      {
        'bookId': i['bookId'],
        'title': 'الأيام',
        'category': 'أدب',
        'author': 'طه حسين',
        'coverUrl': null,
        'returnDate': i['returnDate'],
      },
  ],
};

MockClient fakeServer(
  List<String> log, {
  List<Map<String, dynamic>>? orders,
  List<Map<String, dynamic>>? orderPosts,
  List<Map<String, dynamic>>? notices,
  bool loseOrderReply = false,
}) {
  final saved = orders ?? <Map<String, dynamic>>[];
  return MockClient((req) async {
    log.add(
      '${req.method} ${req.url.path} auth=${req.headers['Authorization'] ?? '-'}',
    );
    switch ('${req.method} ${req.url.path}') {
      case 'POST /auth/login':
        final b = jsonDecode(req.body);
        if (b['password'] != 'demo1234') {
          return _json({
            'error': 'unauthorized',
            'message': 'Wrong phone or password',
          }, 401);
        }
        return _json({
          'token': 'tok1',
          'user': {
            'id': 2,
            'name': 'هادي',
            'phone': b['phone'],
            'role': 'borrower',
          },
        });
      case 'GET /auth/me':
        return req.headers['Authorization'] == 'Bearer tok1'
            ? _json({
                'user': {
                  'id': 2,
                  'name': 'هادي',
                  'phone': '0988111222',
                  'role': 'borrower',
                },
              })
            : _json({'error': 'unauthorized', 'message': 'x'}, 401);
      case 'GET /books':
        return _json({
          'books': [
            {
              'id': 1,
              'title': 'الأيام',
              'category': 'أدب',
              'author': 'طه حسين',
              'quantity': 3,
              'price': 9000,
              'description': '',
              'coverUrl': null,
            },
          ],
        });
      case 'GET /categories':
        return _json({
          'categories': ['أدب'],
        });
      case 'GET /orders':
        return _json({'orders': saved});
      case 'POST /orders':
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        orderPosts?.add(b);
        saved.add(_orderJson(saved.length + 1, b));
        // A dropped reply: the order is saved but the client never hears back.
        if (loseOrderReply) throw Exception('reply lost');
        return _json({'order': saved.last});
      case 'GET /notifications':
        return _json({'notifications': notices ?? []});
      case 'GET /favorites':
        return _json({
          'books': [
            {'id': 1},
          ],
        });
    }
    return _json({'error': 'not_found', 'message': 'nope'}, 404);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('login stores the token, a new Store restores the session, language persists', () async {
    final log = <String>[];
    final s1 = Store(
      client: ApiClient(
        client: fakeServer(log),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s1.load();
    expect(s1.loaded, isTrue);
    expect(s1.current, isNull);
    expect(await s1.login('0988111222', 'bad'), 'بيانات الدخول خاطئة');
    expect(await s1.login('0988111222', 'demo1234'), isNull);
    expect(s1.books.single.title, 'الأيام');
    expect(s1.favorites, {1});
    s1.toggleLang();

    final s2 = Store(
      client: ApiClient(
        client: fakeServer(log),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s2.load(); // simulated app restart
    expect(s2.loaded, isTrue);
    expect(s2.current!.name, 'هادي');
    expect(s2.ar, isFalse);
    expect(s2.books, hasLength(1));
    expect(
      log.any((l) => l.startsWith('GET /auth/me') && l.endsWith('Bearer tok1')),
      isTrue,
    );
  });

  test('network failure gives a friendly message', () async {
    final s = Store(
      client: ApiClient(
        client: MockClient((_) async => throw Exception('down')),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.load();
    expect(await s.login('0988111222', 'demo1234'), contains('الخادم'));
  });

  test('a 401 on a logged-in request ends the session', () async {
    final s = Store(
      client: ApiClient(
        client: fakeServer([]),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.login('0988111222', 'demo1234');
    expect(s.current, isNotNull);
    s.api.token = 'revoked';
    await expectLater(s.api.get('/auth/me'), throwsA(isA<ApiException>()));
    expect(s.current, isNull);
    expect(s.sessionExpired, isTrue);
  });

  test(
    'refresh keeps the last data on failure; a 401 still ends the session',
    () async {
      var mode = 'ok'; // ok | fail | unauth
      final client = MockClient((req) async {
        switch ('${req.method} ${req.url.path}') {
          case 'POST /auth/login':
            return _json({
              'token': 'tok1',
              'user': {
                'id': 2,
                'name': 'هادي',
                'phone': '0988111222',
                'role': 'borrower',
              },
            });
          case 'GET /books':
            if (mode == 'fail') {
              return _json({'error': 'boom', 'message': 'boom'}, 500);
            }
            if (mode == 'unauth') {
              return _json({'error': 'unauthorized', 'message': 'x'}, 401);
            }
            return _json({
              'books': [
                {
                  'id': 1,
                  'title': 'الأيام',
                  'category': 'أدب',
                  'author': 'طه حسين',
                  'quantity': 3,
                  'price': 9000,
                  'description': '',
                  'coverUrl': null,
                },
              ],
            });
          case 'GET /auth/me':
            return _json({
              'user': {
                'id': 2,
                'name': 'هادي',
                'phone': '0988111222',
                'role': 'borrower',
              },
            });
          case 'GET /categories':
            return _json({
              'categories': ['أدب'],
            });
          case 'GET /orders':
            return _json({'orders': []});
          case 'GET /notifications':
            return _json({'notifications': []});
          case 'GET /favorites':
            return _json({
              'books': [
                {'id': 1},
              ],
            });
        }
        return _json({'error': 'not_found', 'message': 'nope'}, 404);
      });
      final s = Store(
        client: ApiClient(client: client, baseUrl: 'http://localhost:3000'),
      );
      await s.load();
      await s.login('0988111222', 'demo1234');
      expect(s.books.single.title, 'الأيام');

      mode = 'fail';
      await s.refresh(); // must swallow the error, not throw
      expect(s.books.single.title, 'الأيام'); // the last data is kept

      mode = 'unauth';
      await s.refresh();
      expect(s.current, isNull);
      expect(s.sessionExpired, isTrue);
    },
  );

  test('two simultaneous place calls send exactly one order', () async {
    final log = <String>[];
    final s = Store(
      client: ApiClient(
        client: fakeServer(log),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.load();
    await s.login('0988111222', 'demo1234');
    final item = OrderItem(
      Book(1, 'الأيام', 'أدب', 'طه حسين', 3, 9000, ''),
      DateTime(2026, 12, 30),
    );
    final a = s.place([item], 'حلب', 'cash');
    final b = s.place([item], 'حلب', 'cash');
    expect(identical(a, b), isTrue); // the second tap reuses the first request
    expect(await a, isNull);
    expect(await b, isNull);
    expect(log.where((l) => l.startsWith('POST /orders')), hasLength(1));
  });

  test('a lost order reply is recovered from the order list', () async {
    cart.clear();
    final log = <String>[];
    final s = Store(
      client: ApiClient(
        client: fakeServer(log, loseOrderReply: true),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.load();
    await s.login('0988111222', 'demo1234');
    cart.add(
      OrderItem(
        Book(1, 'الأيام', 'أدب', 'طه حسين', 3, 9000, ''),
        DateTime(2026, 12, 30),
      ),
    );
    final err = await s.place(List.of(cart), 'حلب', 'cash');
    expect(err, isNull); // treated as placed, not as a network failure
    expect(cart, isEmpty);
    expect(s.orders, hasLength(1)); // the order the server actually saved
  });

  test('refresh keeps books when only notices fail', () async {
    final client = MockClient((req) async {
      switch ('${req.method} ${req.url.path}') {
        case 'POST /auth/login':
          return _json({
            'token': 'tok1',
            'user': {
              'id': 2,
              'name': 'هادي',
              'phone': '0988111222',
              'role': 'borrower',
            },
          });
        case 'GET /books':
          return _json({
            'books': [
              {
                'id': 1,
                'title': 'الأيام',
                'category': 'أدب',
                'author': 'طه حسين',
                'quantity': 3,
                'price': 9000,
                'description': '',
                'coverUrl': null,
              },
            ],
          });
        case 'GET /auth/me':
          return _json({
            'user': {
              'id': 2,
              'name': 'هادي',
              'phone': '0988111222',
              'role': 'borrower',
            },
          });
        case 'GET /orders':
          return _json({'orders': []});
        case 'GET /notifications':
          return _json({'error': 'x', 'message': 'boom'}, 500);
        case 'GET /favorites':
          return _json({'books': []});
      }
      return _json({'error': 'not_found', 'message': 'nope'}, 404);
    });
    final s = Store(
      client: ApiClient(client: client, baseUrl: 'http://localhost:3000'),
    );
    await s.load();
    await s.login('0988111222', 'demo1234');
    expect(s.books.single.title, 'الأيام');
    expect(s.syncError, isNotNull);
  });

  test('the badge counts unseen notices and clears when seen', () async {
    final s = Store(
      client: ApiClient(
        client: fakeServer(
          [],
          notices: [
            {'id': 5, 'ar': 'أ', 'en': 'A'},
            {'kind': 'reminder', 'ar': 'ب', 'en': 'B'}, // no id
          ],
        ),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.load();
    await s.login('0988111222', 'demo1234');
    // The stored id 5 counts; the null-id reminder does not.
    expect(s.unseenNotices, 1);
    s.markNoticesSeen();
    expect(s.unseenNotices, 0);
  });

  test('placing an order sends its fields and clears the cart', () async {
    cart.clear();
    final log = <String>[];
    final posts = <Map<String, dynamic>>[];
    final s = Store(
      client: ApiClient(
        client: fakeServer(log, orderPosts: posts),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.load();
    await s.login('0988111222', 'demo1234');
    cart.add(
      OrderItem(
        Book(1, 'الأيام', 'أدب', 'طه حسين', 3, 9000, ''),
        DateTime(2026, 12, 30),
      ),
    );
    expect(await s.place(List.of(cart), 'حلب - الجميلية', 'transfer'), isNull);
    expect(posts.single['address'], 'حلب - الجميلية');
    expect(posts.single['payment'], 'transfer');
    expect(posts.single['items'], [
      {'bookId': 1, 'returnDate': '2026-12-30'},
    ]);
    expect(cart, isEmpty);
    expect(s.orders, hasLength(1));
  });

  test('logout clears the session and all data', () async {
    cart.clear();
    final seeded = _orderJson(9, {
      'address': 'حلب',
      'payment': 'cash',
      'items': [
        {'bookId': 1, 'returnDate': '2026-12-20'},
      ],
    });
    final s = Store(
      client: ApiClient(
        client: fakeServer([], orders: [seeded]),
        baseUrl: 'http://localhost:3000',
      ),
    );
    await s.load();
    await s.login('0988111222', 'demo1234');
    expect(s.current, isNotNull);
    expect(s.books, isNotEmpty);
    expect(s.orders, isNotEmpty);
    cart.add(
      OrderItem(
        Book(1, 'الأيام', 'أدب', 'طه حسين', 3, 9000, ''),
        DateTime(2026, 12, 30),
      ),
    );
    s.logout();
    expect(s.current, isNull);
    expect(s.books, isEmpty);
    expect(s.orders, isEmpty);
    expect(s.notices, isEmpty);
    expect(cart, isEmpty);
    expect(s.api.token, isNull);
    expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
  });
}
