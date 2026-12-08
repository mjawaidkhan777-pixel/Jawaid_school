import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'api/parent_repository.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'state/session.dart';
import 'ui/theme.dart';
import 'ui/tokens.dart';

/// Makes the session and repository available to every screen.
class AppScope extends InheritedNotifier<Session> {
  const AppScope({
    super.key,
    required Session session,
    required this.repo,
    required super.child,
  }) : super(notifier: session);
  final ParentRepository repo;

  Session get session => notifier!;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;
}

class ParentApp extends StatefulWidget {
  const ParentApp({super.key, required this.session, required this.repo});
  final Session session;
  final ParentRepository repo;

  factory ParentApp.production() {
    final api = ApiClient();
    return ParentApp(
      session: Session(api: api, store: const SecureTokenStore()),
      repo: ParentRepository(api),
    );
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
    // Rebuilds when the school's branding arrives, so the whole app takes its colour.
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => AppScope(
        session: widget.session,
        repo: widget.repo,
        child: MaterialApp(
          title: widget.session.school?.shortName ?? 'School Parent',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(
            parseHex(widget.session.school?.brandColor) ??
                AppColors.defaultBrand,
          ),
          home: const _AuthGate(),
        ),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    if (session.restoring) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.primary,
        body: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }
    return session.signedIn ? const HomeShell() : const LoginScreen();
  }
}
