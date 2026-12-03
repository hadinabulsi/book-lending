// Shared, server-shaped JSON fixtures for the mobile tests. Values a test
// varies are parameters; everything else matches what the API returns.

/// A book JSON as the API returns it in `GET /books`.
Map<String, dynamic> book(
  int id,
  String title, {
  int qty = 3,
  String category = 'Fiction',
  String author = 'Some Author',
  num price = 12000,
  String description = 'A short description.',
  String? coverUrl,
}) => {
  'id': id,
  'title': title,
  'category': category,
  'author': author,
  'quantity': qty,
  'price': price,
  'description': description,
  'coverUrl': coverUrl,
};

/// A single order item JSON.
Map<String, dynamic> orderItem(
  int bookId, {
  required String title,
  required String category,
  required String author,
  required String returnDate,
  String? coverUrl,
}) => {
  'bookId': bookId,
  'title': title,
  'category': category,
  'author': author,
  'coverUrl': coverUrl,
  'returnDate': returnDate,
};

/// An order JSON as the API returns it. Without [items] it builds one item
/// from [title], [category], [author] and [returnDate].
Map<String, dynamic> order(
  int id,
  String status, {
  String title = 'Dune',
  String category = 'Fiction',
  String author = 'Frank Herbert',
  String returnDate = '2026-12-20',
  String address = 'حلب - الجميلية',
  String payment = 'cash',
  String createdAt = '2026-11-01 10:00:00',
  List<Map<String, dynamic>>? items,
}) => {
  'id': id,
  'userId': 2,
  'userName': 'هادي',
  'address': address,
  'payment': payment,
  'status': status,
  'paid': false,
  'createdAt': createdAt,
  'items':
      items ??
      [
        orderItem(
          1,
          title: title,
          category: category,
          author: author,
          returnDate: returnDate,
        ),
      ],
};
