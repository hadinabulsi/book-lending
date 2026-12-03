import 'dart:async';

import 'package:book_lending/core/demo.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/notifications.dart';
import 'package:book_lending/data/api_client.dart';
import 'package:book_lending/data/repositories.dart';
import 'package:book_lending/models/models.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App state (view-model). Holds the last data fetched from the server and exposes
/// actions. The only things saved on the device are the session token and language.
class Store extends ChangeNotifier {
  Store({ApiClient? client}) : api = client ?? ApiClient() {
    auth = AuthRepository(api);
    bookRepo = BookRepository(api);
    orderRepo = OrderRepository(api);
    noticeRepo = NoticeRepository(api);
    reportRepo = ReportRepository(api);
    adminRepo = AdminRepository(api);
    api.onSessionExpired = _expire;
  }

  /// True when the server ended our session, so the app can say why.
  bool sessionExpired = false;
  String? sessionExpiredText;
  void _expire(ApiException e) {
    if (current == null) return;
    logout();
    sessionExpired = true;
    sessionExpiredText = errText(e);
    notifyListeners();
  }

  final ApiClient api;
  late final AuthRepository auth;
  late final BookRepository bookRepo;
  late final OrderRepository orderRepo;
  late final NoticeRepository noticeRepo;
  late final ReportRepository reportRepo;
  late final AdminRepository adminRepo;

  User? current;
  bool ar = true;
  bool loaded = false;
  bool restoreFailed = false;
  String? syncError; // last refresh failure, for a retry banner
  int _gen = 0; // bumped on logout so stale responses cannot write
  int _req = 0; // newest refresh wins; a slow reply must not undo a newer one
  int _ordersLimit = 50; // orders are fetched in pages
  bool ordersHasMore = false;
  Future<String?>? _placing; // one order POST at a time; a second tap reuses it
  final Set<int> _reminders = {};
  int _lastSeenNoticeId = 0;
  List<Book> books = [];
  List<String> categories = [];
  List<Order> orders = [];
  List<Notice> notices = [];
  Set<int> favorites = {};
  SharedPreferences? _sp;
  final _secure = const FlutterSecureStorage();

  String t(String a, String e) => ar ? a : e;

  /// Server message in the user's language where we know the case.
  String errText(Object e) {
    if (e is ApiException) {
      if (e.status == 0) {
        return t(
          'تعذر الاتصال بالخادم. تأكد أنه يعمل.',
          'Cannot reach the server. Is it running?',
        );
      }
      switch (e.code) {
        case 'unauthorized':
          return sessionExpired
              ? t(
                  'انتهت الجلسة، سجّل الدخول من جديد',
                  'Your session ended, please log in again',
                )
              : t('بيانات الدخول خاطئة', 'Wrong phone or password');
        case 'owner_signup_locked':
          return t(
            'حسابات المالك بدعوة فقط: أدخل رمز الدعوة',
            'Owner accounts are by invitation: enter the invite code',
          );
        case 'account_disabled':
          return t('هذا الحساب معطّل', 'This account is disabled');
        case 'bad_transition':
          return t(
            'لا يمكن تنفيذ هذه الخطوة على الطلب',
            'That step is not allowed for this order',
          );
        case 'bad_return_date':
          return t('تاريخ الإرجاع غير صالح', 'Invalid return date');
        case 'self_lockout':
          return t(
            'لا يمكنك تعطيل نفسك أو إنقاص صلاحيتك',
            'You cannot disable or demote yourself',
          );
        case 'book_archived':
          return t(
            'هذا الكتاب لم يعد متاحاً',
            'This book is no longer available',
          );
        case 'phone_taken':
          return t('الرقم مسجل مسبقاً', 'Phone already registered');
        case 'out_of_stock':
          return t('الكتاب غير متوفر', 'Book is out of stock');
        case 'already_imported':
          return t(
            'هذا الكتاب مضاف مسبقاً',
            'This book is already in the library',
          );
        case 'external_unavailable':
          return t(
            'خدمة الكتب غير متاحة حالياً، أدخل البيانات يدوياً',
            'Book service unavailable, enter details manually',
          );
        case 'validation':
          return t('تحقق من الحقول المدخلة', 'Check the entered fields');
        case 'too_many_requests':
          return t(
            'محاولات كثيرة، حاول لاحقاً',
            'Too many attempts, try again later',
          );
      }
      return t('حدث خطأ، حاول مرة أخرى', 'Something went wrong, try again');
    }
    return e.toString();
  }

  // ---- session (the only local persistence)
  Future<void> load() async {
    restoreFailed = false;
    try {
      _sp = await SharedPreferences.getInstance();
      ar = _sp!.getBool('ar') ?? true;
      _lastSeenNoticeId = _sp!.getInt('lastSeenNotice') ?? 0;
      await _sp!.remove(
        'token',
      ); // drop a token an older build left in plain prefs
      final q = demoParams();
      if (q['lang'] == 'en') ar = false;
      String? tok;
      try {
        tok = await _secure.read(key: 'token');
      } catch (_) {
        tok = null; // a broken keystore entry must not block the app
      }
      if (q['demo'] != null) {
        await login(
          q['demo'] == 'owner' ? '0999000000' : '0988111222',
          kDemoPassword,
        );
      } else if (tok != null) {
        api.token = tok;
        try {
          current = await auth.me();
          await refresh();
        } catch (e) {
          // A 401 means the stored token is dead; anything else must not block
          // the first frame with a bad reply.
          if (e is ApiException && e.status == 401) {
            api.token = null;
            unawaited(_secure.delete(key: 'token'));
          } else {
            restoreFailed =
                true; // token kept: offer a retry instead of a retype
          }
        }
      }
    } catch (_) {
      // Storage unavailable: still finish loading so the login screen can show.
    } finally {
      loaded = true;
      notifyListeners();
    }
  }

  Future<String?> _enter((String, User) r) async {
    api.token = r.$1;
    current = r.$2;
    await _secure.write(key: 'token', value: r.$1);
    await refresh();
    return null;
  }

  Future<String?> register(
    String name,
    String phone,
    String pass,
    bool owner, {
    String inviteCode = '',
  }) async {
    if (!RegExp(r'^09\d{8}$').hasMatch(phone)) {
      return t(
        'رقم موبايل غير صالح (09xxxxxxxx)',
        'Invalid phone (09xxxxxxxx)',
      );
    }
    if (name.trim().isEmpty || pass.length < 8) {
      return t(
        'أكمل الحقول (كلمة السر 8 أحرف)',
        'Fill fields (password 8+ chars)',
      );
    }
    try {
      return await _enter(
        await auth.register(
          name.trim(),
          phone,
          pass,
          owner,
          inviteCode: inviteCode.trim(),
        ),
      );
    } catch (e) {
      return errText(e);
    }
  }

  Future<String?> login(String phone, String pass) async {
    try {
      return await _enter(await auth.login(phone, pass));
    } catch (e) {
      return errText(e);
    }
  }

  void logout() {
    _gen++;
    current = null;
    api.token = null;
    books = [];
    orders = [];
    notices = [];
    favorites = {};
    categories = [];
    _reminders.clear();
    _ordersLimit = 50;
    ordersHasMore = false;
    cart.clear();
    unawaited(_secure.delete(key: 'token'));
    unawaited(Notifications.instance.cancelAll());
    notifyListeners();
  }

  void toggleLang() {
    ar = !ar;
    _sp?.setBool('ar', ar);
    notifyListeners();
  }

  /// The cart is a plain global list; pages that edit it ping the listeners.
  void cartChanged() => notifyListeners();

  // ---- data
  /// Re-fetches everything the signed-in user can see.
  Future<void> refresh() async {
    final gen = _gen;
    final u = current;
    if (u == null) return;
    final req = ++_req;
    Object? fail;
    // Each endpoint keeps its last value on failure, so one bad reply cannot
    // hide the four that succeeded.
    Future<T> keep<T>(Future<T> r, T prev) => r.catchError((Object e) {
      if (!(e is ApiException && e.status == 401)) fail ??= e;
      return prev;
    });
    final fav = u.isOwner
        ? Future.value(favorites)
        : keep(bookRepo.favoriteIds().then((v) => v.toSet()), favorites);
    final r = await Future.wait<Object?>([
      keep(bookRepo.list(), books),
      keep(orderRepo.list(limit: _ordersLimit), orders),
      keep(noticeRepo.list(), notices),
      keep(auth.me(), u),
      fav,
    ]);
    if (gen != _gen || req != _req) return;
    books = r[0] as List<Book>;
    orders = r[1] as List<Order>;
    ordersHasMore = orders.length >= _ordersLimit && _ordersLimit < 200;
    notices = r[2] as List<Notice>;
    current = r[3] as User;
    favorites = r[4] as Set<int>;
    categories = {
      for (final b in books)
        if (!b.archived) b.category,
    }.toList()..sort();
    syncError = fail == null ? null : errText(fail!);
    unawaited(_syncReminders(u, gen));
    notifyListeners();
  }

  /// Older orders load in pages so a long history is never fetched in one request.
  Future<String?> loadMoreOrders() async {
    if (!ordersHasMore) return null;
    _ordersLimit = _ordersLimit + 50 > 200 ? 200 : _ordersLimit + 50;
    try {
      orders = await orderRepo.list(limit: _ordersLimit);
      ordersHasMore = orders.length >= _ordersLimit && _ordersLimit < 200;
      notifyListeners();
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  // shortcut: reminders come from the loaded order page; an open loan older than the page is not scheduled.
  /// The reader, not the owner, gets the return reminders. Called after every refresh.
  Future<void> _syncReminders(User u, int gen) async {
    if (u.isOwner) return;
    final active = <int>{
      for (final o in orders)
        if (o.status == OrderStatus.sent || o.status == OrderStatus.received)
          o.id,
    };
    for (final o in orders) {
      if (active.contains(o.id) && !_reminders.contains(o.id)) {
        final ok = await Notifications.instance.scheduleReturnReminders(o, ar);
        if (ok && gen == _gen) _reminders.add(o.id);
      }
    }
    for (final id in _reminders.toList()) {
      if (active.contains(id)) continue;
      _reminders.remove(id);
      for (final o in orders) {
        if (o.id == id) {
          unawaited(Notifications.instance.cancelReturnReminders(o));
          break;
        }
      }
    }
  }

  List<Notice> myNotices() => notices;
  int get unseenNotices =>
      notices.where((n) => n.id != null && n.id! > _lastSeenNoticeId).length;

  /// Marks every stored notice seen so the badge count drops to zero.
  void markNoticesSeen() {
    var max = _lastSeenNoticeId;
    for (final n in notices) {
      final id = n.id;
      if (id != null && id > max) max = id;
    }
    if (max == _lastSeenNoticeId) return;
    _lastSeenNoticeId = max;
    _sp?.setInt('lastSeenNotice', max);
    notifyListeners();
  }

  bool isFav(Book b) => favorites.contains(b.id);

  Future<String?> toggleFav(Book b) async {
    try {
      if (isFav(b)) {
        await bookRepo.removeFavorite(b.id);
        favorites.remove(b.id);
      } else {
        await bookRepo.addFavorite(b.id);
        favorites.add(b.id);
      }
      notifyListeners();
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  Future<String?> addBook({
    required String title,
    required String author,
    required String category,
    required int qty,
    required double price,
    String description = '',
    String? coverUrl,
    String? externalId,
  }) async {
    try {
      await bookRepo.create(
        title: title,
        author: author,
        category: category,
        qty: qty,
        price: price,
        description: description,
        coverUrl: coverUrl,
        externalId: externalId,
      );
      await refresh();
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  Future<String?> place(
    List<OrderItem> items,
    String address,
    String payment,
  ) {
    // Two taps before the next frame must not send two orders.
    return _placing ??= _placeOnce(
      items,
      address,
      payment,
    ).whenComplete(() => _placing = null);
  }

  Future<String?> _placeOnce(
    List<OrderItem> items,
    String address,
    String payment,
  ) async {
    final before = orders.map((o) => o.id).toSet();
    try {
      final o = await orderRepo.place(items, address, payment);
      unawaited(Notifications.instance.newOrder(o, ar));
      cart.clear();
      await refresh();
      return null;
    } catch (e) {
      // A timeout can hide an order the server already saved. If the list now
      // holds a new order, treat the placement as done instead of inviting a
      // retry that would duplicate it.
      if (e is ApiException && e.status == 0) {
        try {
          final now = await orderRepo.list(limit: _ordersLimit);
          if (now.any((o) => !before.contains(o.id))) {
            orders = now;
            cart.clear();
            notifyListeners();
            return null;
          }
        } catch (_) {
          // Keep the original network error.
        }
      }
      return errText(e);
    }
  }

  Future<String?> setStatus(Order o, OrderStatus s) async {
    try {
      await orderRepo.setStatus(o.id, s);
      await refresh();
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  Future<String?> updateBook(int id, Map<String, dynamic> fields) async {
    try {
      await bookRepo.update(id, fields);
      await refresh();
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  /// Returns an error message, or null. [archived] tells the caller what happened.
  Future<({String? err, bool archived})> deleteBook(int id) async {
    try {
      final a = await bookRepo.remove(id);
      await refresh();
      return (err: null, archived: a);
    } catch (e) {
      return (err: errText(e), archived: false);
    }
  }

  Future<String?> updateUser(int id, Map<String, dynamic> fields) async {
    try {
      await adminRepo.updateUser(id, fields);
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  Future<String?> setPaid(Order o, bool v) async {
    try {
      await orderRepo.setPaid(o.id, v);
      await refresh();
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  Future<List<User>> users() => adminRepo.users();

  Future<String?> sendNotice(String text, {int? userId}) async {
    try {
      await adminRepo.notify(text, userId: userId);
      return null;
    } catch (e) {
      return errText(e);
    }
  }

  Future<Report> report(int days) => reportRepo.summary(days);
}

Store store =
    Store(); // not final so tests can swap in a Store with a fake server
