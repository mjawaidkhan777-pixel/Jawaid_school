import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'api/parent_repository.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'state/session.dart';

/// Makes the session and repository available to every screen.
class AppScope extends InheritedNotifier<Session> {
  const AppScope({super.key, required Session session, required this.repo, required super.child}) : super(notifier: session);
  final ParentRepository repo;

  Session get session => notifier!;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;
}

const _brand = Color(0xFF0F3D5E);
const _accent = Color(0xFF0E8F7E);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: _accent, primary: _accent, secondary: _brand, surface: Colors.white);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF4F6F9),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Color(0xFF17212F), elevation: 0, scrolledUnderElevation: 1, centerTitle: false),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE3E7EE))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      filled: true,
      fillColor: Colors.white,
    ),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: Color(0xFFE3F4F1)),
  );
}

class ParentApp extends StatefulWidget {
  const ParentApp({super.key, required this.session, required this.repo});
  final Session session;
  final ParentRepository repo;

  factory ParentApp.production() {
    final api = ApiClient();
    return ParentApp(session: Session(api: api, store: const SecureTokenStore()), repo: ParentRepository(api));
  }

  @override
  State<ParentApp> createState() => _ParentAppState();
}

class _ParentAppState extends State<ParentApp> {
  @override
  void initState() {
    super.initState();
    widget.session.restore();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      session: widget.session,
      repo: widget.repo,
      child: MaterialApp(
        title: 'School Parent',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    if (session.restoring) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return session.signedIn ? const HomeShell() : const LoginScreen();
  }
}
