import 'dart:async';

import 'package:book_lending/app.dart';
import 'package:book_lending/core/notifications.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const App());
  // Started after the first frame so loading timezone data and requesting the
  // notification permission cannot delay startup. Notification methods await
  // this same future, so none can fire before the plugin is ready.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(Notifications.instance.init());
  });
  await store.load();
}
