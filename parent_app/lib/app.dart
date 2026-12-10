import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'api/parent_repository.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'state/session.dart';
import 'ui/theme.dart';
import 'ui/tokens.dart';
import 'l10n/l10n.dart';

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
  late String _language = widget.session.language;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
    widget.session.restore();
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  /// When the language changes, every screen is rebuilt in place (open pages
  /// and the current tab stay where they are) so all text switches at once.
  void _onSession() {
    if (_language == widget.session.language) return;
    _language = widget.session.language;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    });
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
          title: widget.session.school?.shortName ?? tr('School Parent'),
          debugShowCheckedModeBanner: false,
          // English or Urdu. Urdu also turns the whole layout right to left.
          locale: Locale(widget.session.language),
          supportedLocales: const [Locale('en'), Locale('ur')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildTheme(
            parseHex(widget.session.school?.brandColor) ??
                AppColors.defaultBrand,
          ),
          // Naskh letters are small for their size, so Urdu text is drawn a little larger.
          builder: (context, child) {
            if (!Lang.isUrdu) return child!;
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(100) / 100 * 1.1)),
              child: child!,
            );
          },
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
