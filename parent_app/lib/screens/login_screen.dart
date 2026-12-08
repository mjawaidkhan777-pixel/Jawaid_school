import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).session.signIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final school = AppScope.of(context).session.school;
    final brand = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: shade(brand, -0.12),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [shade(brand, 0.02), shade(brand, -0.16)],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        // ---- school identity
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 40, 24, 36),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.18),
                                ),
                                child: const SchoolLogo(size: 96, onDark: true),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                school?.name ?? 'School Parent',
                                textAlign: TextAlign.center,
                                style: text.headlineSmall?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              if (school?.motto != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  school!.motto!,
                                  textAlign: TextAlign.center,
                                  style: text.bodyMedium?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.75),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // ---- sign-in panel (fills the rest of the screen)
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(32),
                              ),
                            ),
                            padding: EdgeInsets.fromLTRB(
                              24,
                              30,
                              24,
                              24 + MediaQuery.paddingOf(context).bottom,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 440,
                                ),
                                child: Form(
                                  key: _form,
                                  child: AutofillGroup(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Parent sign in',
                                          style: text.headlineSmall,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Use the email and password the school gave you.',
                                          style: text.bodyMedium?.copyWith(
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 24),
                                        TextFormField(
                                          controller: _email,
                                          decoration: const InputDecoration(
                                            labelText: 'Email',
                                            prefixIcon: Icon(
                                              Icons.mail_outline_rounded,
                                            ),
                                          ),
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          textInputAction: TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.username,
                                            AutofillHints.email,
                                          ],
                                          validator: (v) =>
                                              (v == null || !v.contains('@'))
                                              ? 'Enter your email'
                                              : null,
                                        ),
                                        const SizedBox(height: 14),
                                        TextFormField(
                                          controller: _password,
                                          obscureText: _hide,
                                          decoration: InputDecoration(
                                            labelText: 'Password',
                                            prefixIcon: const Icon(
                                              Icons.lock_outline_rounded,
                                            ),
                                            suffixIcon: IconButton(
                                              tooltip: _hide
                                                  ? 'Show password'
                                                  : 'Hide password',
                                              icon: Icon(
                                                _hide
                                                    ? Icons.visibility_outlined
                                                    : Icons
                                                          .visibility_off_outlined,
                                              ),
                                              onPressed: () => setState(
                                                () => _hide = !_hide,
                                              ),
                                            ),
                                          ),
                                          autofillHints: const [
                                            AutofillHints.password,
                                          ],
                                          validator: (v) =>
                                              (v == null || v.isEmpty)
                                              ? 'Enter your password'
                                              : null,
                                          onFieldSubmitted: (_) => _submit(),
                                        ),
                                        if (_error != null) ...[
                                          const SizedBox(height: 14),
                                          Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: AppColors.dangerSoft,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.error_outline,
                                                  color: AppColors.danger,
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    _error!,
                                                    style: const TextStyle(
                                                      color: AppColors.danger,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 22),
                                        FilledButton(
                                          onPressed: _busy ? null : _submit,
                                          child: _busy
                                              ? const SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2.5,
                                                        color: Colors.white,
                                                      ),
                                                )
                                              : const Text('Sign in'),
                                        ),
                                        const SizedBox(height: 14),
                                        if (school?.phone != null)
                                          TextButton.icon(
                                            onPressed: () => launchUrl(
                                              Uri(
                                                scheme: 'tel',
                                                path: school!.phone!.replaceAll(
                                                  ' ',
                                                  '',
                                                ),
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.call_outlined,
                                              size: 18,
                                            ),
                                            label: const Text(
                                              'Forgot password? Call the school office',
                                            ),
                                          )
                                        else
                                          Text(
                                            'Forgot your password? Please contact the school office.',
                                            textAlign: TextAlign.center,
                                            style: text.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
