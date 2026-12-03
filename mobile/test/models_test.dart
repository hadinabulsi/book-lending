import 'package:book_lending/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Order _order(String status) => Order.fromJson({
  'id': 1,
  'userId': 2,
  'userName': 'a',
  'address': 'x',
  'payment': 'cash',
  'status': status,
  'paid': false,
  'createdAt': '2026-01-01 10:00:00',
  'items': [],
});

void main() {
  test('order parses the new statuses and book parses archived', () {
    for (final s in ['returned', 'cancelled', 'rejected']) {
      expect(_order(s).status.name, s);
    }
    // An unknown status must not throw; it falls back to preparing.
    expect(_order('overdue').status, OrderStatus.preparing);
    final b = Book.fromJson({
      'id': 1,
      'title': 't',
      'category': 'c',
      'author': 'a',
      'quantity': 1,
      'price': 5,
      'archived': true,
    });
    expect(b.archived, true);
  });
}
