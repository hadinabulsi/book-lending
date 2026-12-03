import 'package:book_lending/core/theme.dart';
import 'package:book_lending/features/auth/auth_page.dart';
import 'package:book_lending/features/home/home_page.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

final navKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (_, _) {
      if (store.loaded && store.current == null) _afterLogout();
      return MaterialApp(
        navigatorKey: navKey,
        scaffoldMessengerKey: messengerKey,
        debugShowCheckedModeBanner: false,
        title: 'Book Lending',
        theme: buildTheme(),
        builder: (c, w) => Directionality(
          textDirection: store.ar ? TextDirection.rtl : TextDirection.ltr,
          child: w!,
        ),
        home: !store.loaded
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : store.current == null
            ? const AuthPage()
            : const HomePage(),
      );
    },
  );

  /// Close any page still open above the root and say why, if the server ended the session.
  void _afterLogout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navKey.currentState?.popUntil((r) => r.isFirst);
      if (store.sessionExpired) {
        store.sessionExpired = false;
        messengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              store.sessionExpiredText ??
                  store.t(
                    'انتهت الجلسة، سجّل الدخول من جديد',
                    'Your session ended, please log in again',
                  ),
            ),
          ),
        );
      }
    });
  }
}
