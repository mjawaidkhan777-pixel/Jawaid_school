import '../widgets/language_switch.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../widgets/common.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';

import 'package:url_launcher/url_launcher.dart';

import 'help_screen.dart';
import '../l10n/l10n.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final user = session.user;
    final school = session.school;
    final brand = Theme.of(context).colorScheme.primary;
    final initials = (user?.name ?? '?')
        .split(' ')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0])
        .take(2)
        .join();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Account'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 32),
        children: [
          Surface(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                KidAvatar(initials: initials, color: brand, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? '',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr('Parent account'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionHeader(tr('Language')),
          Surface(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconBadge(Icons.translate_rounded, color: Color(0xFF0EA5E9), size: 40),
                    const SizedBox(width: 14),
                    Expanded(child: Text(tr('App language'), style: Theme.of(context).textTheme.titleSmall)),
                  ],
                ),
                const SizedBox(height: 12),
                const LanguageSwitch(),
              ],
            ),
          ),
          SectionHeader(tr('Help')),
          Surface(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: _Row(
              icon: Icons.menu_book_rounded,
              color: const Color(0xFF8B5CF6),
              title: tr('Help & guides'),
              subtitle: tr('Short videos and step-by-step guides'),
              onTap: () => openHelp(context),
            ),
          ),
          if (school != null) ...[
            SectionHeader(tr('Contact the school')),
            Surface(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  ListTile(
                    leading: const SchoolLogo(size: 42),
                    title: Text(school.name),
                    subtitle: school.address != null
                        ? Text(school.address!)
                        : (school.motto != null ? Text(school.motto!) : null),
                  ),
                  if (school.phone != null) ...[
                    const Divider(indent: 72, endIndent: 16),
                    _Row(
                      icon: Icons.call_rounded,
                      color: AppColors.success,
                      title: tr('Call the office'),
                      subtitle: ltr(school.phone!),
                      onTap: () => launchUrl(
                        Uri(
                          scheme: 'tel',
                          path: school.phone!.replaceAll(' ', ''),
                        ),
                      ),
                    ),
                  ],
                  if (school.email != null) ...[
                    const Divider(indent: 72, endIndent: 16),
                    _Row(
                      icon: Icons.mail_rounded,
                      color: AppColors.info,
                      title: tr('Email the office'),
                      subtitle: school.email!,
                      onTap: () =>
                          launchUrl(Uri(scheme: 'mailto', path: school.email!)),
                    ),
                  ],
                ],
              ),
            ),
          ],
          SectionHeader(tr('Security')),
          Surface(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _Row(
                  icon: Icons.lock_rounded,
                  color: const Color(0xFF6366F1),
                  title: tr('Change password'),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const _ChangePassword(),
                  ),
                ),
                const Divider(indent: 72, endIndent: 16),
                _Row(
                  icon: Icons.logout_rounded,
                  color: AppColors.danger,
                  title: tr('Sign out'),
                  danger: true,
                  onTap: () async {
                    if (await confirm(
                      context,
                      title: tr('Sign out?'),
                      message: tr('You will need your password to sign in again.'),
                      action: tr('Sign out'),
                    )) {
                      await session.signOut();
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: IconBadge(icon, color: color, size: 42),
    title: Text(
      title,
      style: danger ? const TextStyle(color: AppColors.danger) : null,
    ),
    subtitle: subtitle != null ? Text(subtitle!) : null,
    trailing: danger
        ? null
        : const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
  );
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
      showSnack(context, tr('Password changed.'));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Change password'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 14),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(_error!, style: const TextStyle(color: kBad)),
            ),
          TextFormField(
            // Emails, passwords, phone numbers and amounts read left to right, even in Urdu.
            textDirection: TextDirection.ltr,
            textAlign: latinAlign,
            controller: _current,
            obscureText: true,
            decoration: InputDecoration(labelText: tr('Current password')),
            validator: (v) => (v ?? '').isEmpty ? tr('Required') : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            textDirection: TextDirection.ltr,
            textAlign: latinAlign,
            controller: _next,
            obscureText: true,
            decoration: InputDecoration(
              labelText: tr('New password'),
              helperText: tr('At least 8 characters'),
            ),
            validator: (v) =>
                (v ?? '').length < 8 ? tr('At least 8 characters') : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            textDirection: TextDirection.ltr,
            textAlign: latinAlign,
            controller: _confirm,
            obscureText: true,
            decoration: InputDecoration(labelText: tr('Repeat new password')),
            validator: (v) => v != _next.text ? tr('Passwords do not match') : null,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(tr('Change password')),
          ),
        ],
      ),
    ),
  );
}
