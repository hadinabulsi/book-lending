// Plain data classes parsed from the Fastify API's JSON.

/// Shared leaf helpers: the API's plain date and the price text used in the UI.
String fmt(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String priceText(double price, String unit) =>
    '${price.toStringAsFixed(0)}\u00A0$unit';

class User {
  final int id;
  final String name, phone;
  final bool isOwner, active;
  final int orderCount, openLoans; // only filled in the owner's user list
  User(
    this.id,
    this.name,
    this.phone,
    this.isOwner, {
    this.active = true,
    this.orderCount = 0,
    this.openLoans = 0,
  });
  factory User.fromJson(Map<String, dynamic> j) => User(
    j['id'],
    j['name'],
    j['phone'],
    j['role'] == 'owner',
    active: j['active'] ?? true,
    orderCount: j['orderCount'] ?? 0,
    openLoans: j['openLoans'] ?? 0,
  );
}

class Book {
  final int id;
  final String title, category, author, description;
  final int qty;
  final double price;
  final String? coverUrl;
  final bool archived; // hidden from readers
  Book(
    this.id,
    this.title,
    this.category,
    this.author,
    this.qty,
    this.price,
    this.description, {
    this.coverUrl,
    this.archived = false,
  });
  factory Book.fromJson(Map<String, dynamic> j) => Book(
    j['id'],
    j['title'],
    j['category'],
    j['author'],
    j['quantity'],
    (j['price'] as num).toDouble(),
    j['description'] ?? '',
    coverUrl: j['coverUrl'],
    archived: j['archived'] ?? false,
  );
  @override
  bool operator ==(Object other) => other is Book && other.id == id;
  @override
  int get hashCode => id;
}

/// A search result from the Open Library proxy (not yet in our catalogue).
class CatalogResult {
  final String externalId, title, author, category, description;
  final List<String> subjects;
  final String? coverUrl;
  final int? year;
  CatalogResult(
    this.externalId,
    this.title,
    this.author,
    this.category,
    this.description,
    this.subjects,
    this.coverUrl,
    this.year,
  );
  factory CatalogResult.fromJson(Map<String, dynamic> j) => CatalogResult(
    j['externalId'],
    j['title'],
    j['author'],
    j['category'],
    j['description'] ?? '',
    List<String>.from(j['subjects'] ?? const []),
    j['coverUrl'],
    j['year'],
  );
}

enum OrderStatus { preparing, sent, received, returned, cancelled, rejected }

class OrderItem {
  final Book book;
  DateTime returnDate;
  OrderItem(this.book, this.returnDate);
}

class Order {
  final int id;
  final User user;
  final List<OrderItem> items;
  final String address, payment; // payment: 'cash' | 'transfer'
  final OrderStatus status;
  final bool paid;
  final DateTime created;
  Order(
    this.id,
    this.user,
    this.items,
    this.address,
    this.payment,
    this.status,
    this.paid,
    this.created,
  );
  factory Order.fromJson(Map<String, dynamic> j) => Order(
    j['id'],
    User(j['userId'], j['userName'], '', false),
    [
      for (final i in j['items'])
        OrderItem(
          Book(
            i['bookId'],
            i['title'],
            i['category'],
            i['author'] ?? '',
            0,
            0,
            '',
            coverUrl: i['coverUrl'],
          ),
          DateTime.parse(i['returnDate']),
        ),
    ],
    j['address'],
    j['payment'],
    OrderStatus.values.asNameMap()[j['status']] ?? OrderStatus.preparing,
    j['paid'],
    DateTime.parse('${j['createdAt']}Z'.replaceFirst(' ', 'T')).toLocal(),
  );
}

class Notice {
  final int? id; // null for computed return reminders
  final String ar, en;
  Notice(this.ar, this.en, {this.id});
  factory Notice.fromJson(Map<String, dynamic> j) =>
      Notice(j['ar'], j['en'], id: j['id'] as int?);
}

class Report {
  final int orders, borrowed, lowStock;
  final Map<String, int> byCategory, byStatus;
  Report(
    this.orders,
    this.borrowed,
    this.lowStock,
    this.byCategory,
    this.byStatus,
  );
  factory Report.fromJson(Map<String, dynamic> j) => Report(
    j['orders'],
    j['borrowed'],
    j['lowStock'] ?? 0,
    Map<String, int>.from(j['byCategory']),
    Map<String, int>.from(j['byStatus']),
  );
}
