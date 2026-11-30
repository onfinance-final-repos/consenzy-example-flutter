// "Open an account" (session server only): full name, Indian mobile number, optional email and preferred language,
// checked on the device with the server's own rules, then POST /signup. On 201 the screen pops with the new customer
// and the sign-in screen signs in as them exactly like a "Log in as" tap, so the privacy choices screen comes next.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../session/backend.dart';
import '../session/signup.dart';
import '../theme/brand.dart';
import '../util/format.dart';
import '../widgets/common.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, required this.backend});

  final ExampleBackend backend;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  String _language = 'en';
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _creating = true);
    try {
      final customer = await widget.backend.signUp(
        fullName: normaliseFullName(_name.text),
        phone: mobileDigits(_phone.text)!, // the 10 digits; the server adds +91
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
        preferredLanguage: _language,
      );
      if (mounted) Navigator.of(context).pop(customer);
    } catch (e) {
      // 422 / 429 / 502: the server's detail is already in plain words.
      if (mounted) setState(() => _error = e is BackendException ? e.message : describeError(e));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = AppScope.of(context).organization;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              OrgLogo(initials: logoInitials(org.name)),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text('Open your ${org.name} account', style: AppText.title, key: const Key('signup-title')),
              ),
              const SizedBox(height: 4),
              Text(
                'Takes a minute. We ask for your privacy choices next, and share nothing until you agree.',
                style: AppText.body.copyWith(color: Palette.secondary),
              ),
              const SizedBox(height: 24),
              TextFormField(
                key: const Key('signup-name'),
                controller: _name,
                enabled: !_creating,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (v) => validateFullName(v ?? ''),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('signup-phone'),
                controller: _phone,
                enabled: !_creating,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                // A fixed +91 that is always visible (prefixText only shows once the field is focused or filled).
                decoration: InputDecoration(
                  labelText: 'Mobile number',
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 14, right: 6),
                    child: Text('+91',
                        key: const Key('signup-phone-prefix'), style: AppText.body.copyWith(color: Palette.text)),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                ),
                validator: (v) => validateMobile(v ?? ''),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('signup-email'),
                controller: _email,
                enabled: !_creating,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email (optional)'),
                validator: (v) => validateOptionalEmail(v ?? ''),
              ),
              const SizedBox(height: 16),
              Text('Preferred language', style: AppText.label.copyWith(color: Palette.secondary)),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final l in const ['en', 'hi'])
                      ButtonSegment(value: l, label: Text(languageName(l), key: Key('signup-lang-$l'))),
                  ],
                  selected: {_language},
                  onSelectionChanged: _creating ? null : (s) => setState(() => _language = s.first),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                ErrorText(_error!, key: const Key('signup-error')),
              ],
              const SizedBox(height: 24),
              PrimaryButton(
                key: const Key('signup-submit'),
                label: 'Create account',
                busy: _creating,
                onPressed: _create,
              ),
              const SizedBox(height: 16),
              Text(
                'Your details are stored by ${org.name} in Consenzy (demo).',
                style: AppText.caption.copyWith(color: Palette.secondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
