import 'package:book_lending/app.dart';
import 'package:book_lending/core/notifications.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Notifications.instance.init();
  runApp(const App());
  await store.load();
}
