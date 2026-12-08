import 'package:material_ui/material_ui.dart';

import 'account_screen.dart';
import 'fees_screen.dart';
import 'home_screen.dart';
import 'notifications_screen.dart';

/// Bottom navigation: Home, Fees, Alerts, Account.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int _tab = 0;
  // Bumping a key rebuilds that tab, so it reloads after a payment elsewhere.
  final _keys = List.generate(4, (_) => UniqueKey());

  int _unread = 0;

  void goTo(int tab) => setState(() {
    if (tab == 2) _keys[2] = UniqueKey();
    _tab = tab;
  });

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
      NotificationsScreen(key: _keys[2]),
      AccountScreen(key: _keys[3]),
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
            // Re-open alerts fresh so new ones show.
            if (i == 2) {
              _keys[2] = UniqueKey();
              _unread = 0;
            }
            _tab = i;
          }),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Fees',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _unread > 0,
                label: Text('$_unread'),
                child: const Icon(Icons.notifications_outlined),
              ),
              selectedIcon: const Icon(Icons.notifications_rounded),
              label: 'Alerts',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Account',
            ),
          ],
        ),
      ),
    );
  }
}
