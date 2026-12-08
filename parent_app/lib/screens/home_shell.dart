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

  void goTo(int tab) => setState(() => _tab = tab);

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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          // Re-open alerts fresh so new ones show.
          if (i == 2) _keys[2] = UniqueKey();
          _tab = i;
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Fees'),
          NavigationDestination(icon: Icon(Icons.notifications_outlined), selectedIcon: Icon(Icons.notifications), label: 'Alerts'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
        ],
      ),
    );
  }
}
