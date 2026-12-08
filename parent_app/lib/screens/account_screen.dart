import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../widgets/common.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final user = session.user;
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: ChildAvatar(initials: (user?.name ?? '?').split(' ').map((p) => p.isEmpty ? '' : p[0]).take(2).join()),
              title: Text(user?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Parent'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.password),
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const _ChangePassword()),
              ),
              const Divider(height: 1),
              const ListTile(
                leading: Icon(Icons.support_agent),
                title: Text('Need help?'),
                subtitle: Text('Contact the school office for login, fee or card questions.'),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout, color: kBad),
              title: const Text('Sign out', style: TextStyle(color: kBad)),
              onTap: () async {
                if (await confirm(context, title: 'Sign out?', message: 'You will need your password to sign in again.', action: 'Sign out')) {
                  await session.signOut();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangePassword extends StatefulWidget {
  const _ChangePassword();

  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).repo.changePassword(_current.text, _next.text);
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, 'Password changed.');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Change password', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, style: const TextStyle(color: kBad))),
            TextFormField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'Current password'), validator: (v) => (v ?? '').isEmpty ? 'Required' : null),
            const SizedBox(height: 12),
            TextFormField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 8 characters'), validator: (v) => (v ?? '').length < 8 ? 'At least 8 characters' : null),
            const SizedBox(height: 12),
            TextFormField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'Repeat new password'), validator: (v) => v != _next.text ? 'Passwords do not match' : null),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _submit, child: const Text('Change password')),
          ]),
        ),
      );
}
