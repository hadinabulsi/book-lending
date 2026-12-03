import 'package:book_lending/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// System (local) notifications. Active on Android/iOS only.
/// On web and in unit tests it is a silent no-op; the in-app
/// notification list keeps working everywhere.
class Notifications {
  static final instance = Notifications._();
  Notifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'book_lending',
      'Book lending',
      channelDescription: 'Return reminders and new order alerts',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void>? _init;

  /// Starts initialization once. Every notification method awaits this, so a
  /// call made before startup finishes still waits instead of being dropped.
  Future<void> init() => _init ??= _initNow();

  Future<void> _initNow() async {
    if (kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Damascus'));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('Notifications disabled: $e');
    }
  }

  /// Confirms to the reader, on their own phone, that their order was placed.
  Future<void> newOrder(Order o, bool ar) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(
        id: o.id * 1000,
        title: ar ? 'تم إرسال طلبك' : 'Order placed',
        body: ar
            ? 'طلب #${o.id} قيد التحضير'
            : 'Order #${o.id} is being prepared',
        notificationDetails: _details,
      );
    } catch (e) {
      debugPrint('notify failed: $e');
    }
  }

  /// Schedule a reminder the day before each book's return date (09:00),
  /// and one on the return day. Called when the order is marked "sent".
  Future<bool> scheduleReturnReminders(Order o, bool ar) async {
    await init();
    if (!_ready) return false;
    try {
      for (var k = 0; k < o.items.length; k++) {
        final item = o.items[k];
        final due = tz.TZDateTime(
          tz.local,
          item.returnDate.year,
          item.returnDate.month,
          item.returnDate.day,
          9,
        );
        final slots = [
          (
            1,
            due.subtract(const Duration(days: 1)),
            ar
                ? 'غداً موعد إرجاع «\u2068${item.book.title}\u2069»'
                : '"\u2068${item.book.title}\u2069" is due tomorrow',
          ),
          (
            2,
            due,
            ar
                ? 'اليوم موعد إرجاع «\u2068${item.book.title}\u2069»'
                : '"\u2068${item.book.title}\u2069" is due today',
          ),
        ];
        for (final s in slots) {
          if (!s.$2.isAfter(tz.TZDateTime.now(tz.local))) continue;
          await _plugin.zonedSchedule(
            id: o.id * 1000 + k * 10 + s.$1,
            title: ar ? 'تذكير بإرجاع كتاب' : 'Return reminder',
            body: s.$3,
            scheduledDate: s.$2,
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
      return true;
    } catch (e) {
      debugPrint('schedule failed: $e');
      return false;
    }
  }

  Future<void> cancelReturnReminders(Order o) async {
    await init();
    if (!_ready) return;
    try {
      for (var k = 0; k < o.items.length; k++) {
        await _plugin.cancel(id: o.id * 1000 + k * 10 + 1);
        await _plugin.cancel(id: o.id * 1000 + k * 10 + 2);
      }
    } catch (e) {
      debugPrint('cancel failed: $e');
    }
  }

  /// Drops every pending notification, e.g. when logging out on a shared device.
  Future<void> cancelAll() async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('cancelAll failed: $e');
    }
  }
}
