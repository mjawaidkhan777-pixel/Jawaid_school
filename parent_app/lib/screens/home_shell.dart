import 'package:material_ui/material_ui.dart';

import 'account_screen.dart';
import 'fees_screen.dart';
import 'home_screen.dart';
import 'messages_screen.dart';
import 'notifications_screen.dart';
import '../l10n/l10n.dart';

/// Bottom navigation: Home, Fees, Messages, Alerts, Account.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int _tab = 0;
  // Bumping a key rebuilds that tab, so it reloads after a payment elsewhere.
  final _keys = List.generate(5, (_) => UniqueKey());

  static const messagesTab = 2, alertsTab = 3;

  int _unread = 0;
  int _unreadMessages = 0;

  void goTo(int tab) => setState(() {
    if (tab == alertsTab || tab == messagesTab) _keys[tab] = UniqueKey();
    _tab = tab;
  });

  /// Unread messages for the Messages badge (set by the home and messages screens).
  void setUnreadMessages(int n) {
    if (mounted && n != _unreadMessages) setState(() => _unreadMessages = n);
  }

  /// New-alert count for the badge (set by the home screen, cleared when Alerts opens).
  void setUnread(int n) {
    if (mounted && n != _unread) setState(() => _unread = n);
  }

  void refreshAll() => setState(() {
    for (var i = 0; i < _keys.length; i++) {
      _keys[i] = UniqueKey();
    }
  });

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(key: _keys[0]),
      FeesScreen(key: _keys[1]),
      MessagesScreen(key: _keys[2]),
      NotificationsScreen(key: _keys[3]),
      AccountScreen(key: _keys[4]),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Color(0x140F172A),
              blurRadius: 20,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() {
            // Re-open messages and alerts fresh so new ones show.
            if (i == messagesTab) _keys[i] = UniqueKey();
            if (i == alertsTab) {
              _keys[i] = UniqueKey();
              _unread = 0;
            }
            _tab = i;
          }),
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: tr('Home'),
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: tr('Fees'),
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _unreadMessages > 0,
                label: Text('$_unreadMessages'),
                child: const Icon(Icons.forum_outlined),
              ),
              selectedIcon: const Icon(Icons.forum_rounded),
              label: tr('Messages'),
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _unread > 0,
                label: Text('$_unread'),
                child: const Icon(Icons.notifications_outlined),
              ),
              selectedIcon: const Icon(Icons.notifications_rounded),
              label: tr('Alerts'),
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: tr('Account'),
            ),
          ],
        ),
      ),
    );
  }
}
