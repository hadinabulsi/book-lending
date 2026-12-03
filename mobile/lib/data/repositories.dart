import 'package:book_lending/data/api_client.dart';
import 'package:book_lending/models/models.dart';

/// Repositories turn API JSON into models. The UI never touches JSON or URLs.

class AuthRepository {
  AuthRepository(this.api);
  final ApiClient api;
  Future<(String, User)> register(
    String name,
    String phone,
    String pass,
    bool owner, {
    String inviteCode = '',
  }) async {
    final r = await api.post('/auth/register', {
      'name': name,
      'phone': phone,
      'password': pass,
      'role': owner ? 'owner' : 'borrower',
      if (owner && inviteCode.isNotEmpty) 'inviteCode': inviteCode,
    });
    return (r['token'] as String, User.fromJson(r['user']));
  }

  Future<(String, User)> login(String phone, String pass) async {
    final r = await api.post('/auth/login', {'phone': phone, 'password': pass});
    return (r['token'] as String, User.fromJson(r['user']));
  }

  Future<User> me() async => User.fromJson((await api.get('/auth/me'))['user']);
}

class BookRepository {
  BookRepository(this.api);
  final ApiClient api;
  Future<List<Book>> list() async => [
    for (final b in (await api.get('/books'))['books']) Book.fromJson(b),
  ];
  Future<List<int>> favoriteIds() async => [
    for (final b in (await api.get('/favorites'))['books']) b['id'] as int,
  ];
  Future<void> addFavorite(int id) => api.put('/favorites/$id');
  Future<void> removeFavorite(int id) => api.delete('/favorites/$id');

  Future<Book> create({
    required String title,
    required String author,
    required String category,
    required int qty,
    required double price,
    String description = '',
    String? coverUrl,
    String? externalId,
  }) async {
    final r = await api.post('/books', {
      'title': title,
      'author': author,
      'category': category,
      'quantity': qty,
      'price': price,
      'description': description,
      'coverUrl': ?coverUrl,
      'externalId': ?externalId,
    });
    return Book.fromJson(r['book']);
  }

  Future<Book> update(int id, Map<String, dynamic> fields) async =>
      Book.fromJson((await api.patch('/books/$id', fields))['book']);

  /// Deletes the book, or archives it when it has order history. Returns true if archived.
  Future<bool> remove(int id) async =>
      (await api.request('DELETE', '/books/$id'))['archived'] == true;

  /// Open Library search through our server (owner only). `stale` = served from old cache.
  Future<({List<CatalogResult> results, bool stale})> searchCatalog(
    String q,
  ) async {
    final r = await api.get('/catalog/search', query: {'q': q, 'limit': '10'});
    return (
      results: [for (final d in r['results']) CatalogResult.fromJson(d)],
      stale: r['stale'] == true,
    );
  }
}

class OrderRepository {
  OrderRepository(this.api);
  final ApiClient api;
  Future<List<Order>> list({int? limit}) async => [
    for (final o
        in (await api.get(
          '/orders',
          query: {if (limit != null) 'limit': '$limit'},
        ))['orders'])
      Order.fromJson(o),
  ];

  Future<Order> place(
    List<OrderItem> items,
    String address,
    String payment,
  ) async {
    String d(DateTime x) =>
        '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    final r = await api.post('/orders', {
      'address': address,
      'payment': payment,
      'items': [
        for (final i in items)
          {'bookId': i.book.id, 'returnDate': d(i.returnDate)},
      ],
    });
    return Order.fromJson(r['order']);
  }

  Future<Order> setStatus(int id, OrderStatus s) async => Order.fromJson(
    (await api.patch('/orders/$id/status', {'status': s.name}))['order'],
  );
  Future<Order> setPaid(int id, bool v) async => Order.fromJson(
    (await api.patch('/orders/$id/paid', {'paid': v}))['order'],
  );
}

class AdminRepository {
  AdminRepository(this.api);
  final ApiClient api;
  Future<List<User>> users() async => [
    for (final u in (await api.get('/users'))['users']) User.fromJson(u),
  ];
  Future<void> updateUser(int id, Map<String, dynamic> fields) =>
      api.patch('/users/$id', fields);

  /// Sends a custom notice to one reader, or to all readers when [userId] is null.
  Future<int> notify(String text, {int? userId}) async =>
      (await api.post('/notices', {'text': text, 'userId': ?userId}))['sent'];
}

class NoticeRepository {
  NoticeRepository(this.api);
  final ApiClient api;
  Future<List<Notice>> list() async => [
    for (final n in (await api.get('/notifications'))['notifications'])
      Notice.fromJson(n),
  ];
}

class ReportRepository {
  ReportRepository(this.api);
  final ApiClient api;
  Future<Report> summary(int days) async => Report.fromJson(
    (await api.get('/reports/summary', query: {'days': '$days'}))['report'],
  );
}
