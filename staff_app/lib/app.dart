import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'core/session.dart';
import 'core/station.dart';
import 'core/storage.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';

/// Gives every screen the login session and this device's scanner state.
class AppScope extends InheritedNotifier<Listenable> {
  AppScope({super.key, required this.session, required this.station, required super.child})
      : super(notifier: Listenable.merge([session, station]));
  final Session session;
  final StaffStation station;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;
}

const brand = Color(0xFF0F3D5E);
const accent = Color(0xFF0E8F7E);
const okGreen = Color(0xFF1B8A4B);
const warnAmber = Color(0xFFB7791F);
const badRed = Color(0xFFC53030);
const offlineBlue = Color(0xFF2B6CB0);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: accent, primary: accent, secondary: brand, surface: Colors.white);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF4F6F9),
    appBarTheme: const AppBarTheme(backgroundColor: brand, foregroundColor: Colors.white, elevation: 0),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE3E7EE))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    ),
    inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), filled: true, fillColor: Colors.white),
  );
}

class StaffApp extends StatefulWidget {
  const StaffApp({super.key, required this.session, required this.station, this.autoTimers = true});
  final Session session;
  final StaffStation station;

  /// Background sync every minute. Off in tests.
  final bool autoTimers;

  factory StaffApp.production() {
    final api = ApiClient();
    return StaffApp(session: Session(api: api, store: const SecureStore()), station: StaffStation(api: api, store: PrefsStore()));
  }

  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> {
  String? _startedFor;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
    () async {
      await widget.station.load();
      await widget.session.restore();
    }();
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  /// After sign-in: download the card list and menu, then keep syncing in the background.
  void _onSession() {
    final u = widget.session.user;
    if (u == null) {
      _startedFor = null;
      return;
    }
    if (_startedFor == u.id) return;
    _startedFor = u.id;
    widget.station.refresh(u).catchError((_) => false);
    if (widget.autoTimers) widget.station.start(u);
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      session: widget.session,
      station: widget.station,
      child: MaterialApp(
        title: 'School Staff',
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
    return session.signedIn ? const HomeScreen() : const LoginScreen();
  }
}
