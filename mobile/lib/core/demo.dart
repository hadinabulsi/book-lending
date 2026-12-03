/// Demo/screenshot mode. Off in normal builds.
/// Enable with: flutter run --dart-define=DEMO=true
/// Then URL parameters (?demo=owner|borrower&lang=en&tab=1&push=add) preselect a user and screen.
const bool kDemo = bool.fromEnvironment('DEMO');
// Empty unless demo mode is on, so the literal is not compiled into normal builds.
const String kDemoPassword = kDemo ? 'demo1234' : '';

Map<String, String> demoParams() => kDemo ? Uri.base.queryParameters : const {};
