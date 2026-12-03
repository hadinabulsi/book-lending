import 'package:book_lending/core/theme.dart';
import 'package:book_lending/features/auth/auth_page.dart';
import 'package:book_lending/features/home/home_page.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

final navKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  bool _wasLoggedOut = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (_, _) {
      // Only on the transition to logged-out: a rebuild while already logged
      // out must not schedule another popUntil.
      final loggedOut = store.loaded && store.current == null;
      if (loggedOut && !_wasLoggedOut) _afterLogout();
      _wasLoggedOut = loggedOut;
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
