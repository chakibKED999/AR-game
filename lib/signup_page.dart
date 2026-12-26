import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'auth_fields.dart';
import 'auth_service.dart';
import 'ui.dart';

class SignupPage extends StatefulWidget {
  const SignupPage(this.service, {super.key, this.existing});
  final AuthService service;
  final User? existing;
  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final form = GlobalKey<FormState>();
  final first = TextEditingController(), last = TextEditingController();
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final existing = widget.existing;
      if (existing != null) {
        await widget.service.saveProfile(existing, first.text, last.text);
      } else {
        await widget.service.signup(
          first.text,
          last.text,
          email.text,
          password.text,
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) message(context, authMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [first, last, email, password]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Mark()),
    body: SafeArea(
      child: Form(
        key: form,
        child: AutofillGroup(
          child: FormBody(
            widget.existing == null
                ? 'Forge Your Oath'
                : 'Complete Tarnished Profile',
            'Only your first name and last initial will appear on the global leaderboard.',
            [
              NameField(first, 'First Name'),
              const SizedBox(height: 15),
              NameField(last, 'Last Name'),
              if (widget.existing == null) ...[
                const SizedBox(height: 15),
                EmailField(email),
                const SizedBox(height: 15),
                PasswordField(password, newAccount: true, submit: submit),
              ],
              const SizedBox(height: 26),
              ActionButton(
                widget.existing == null ? 'Create Account' : 'Save Profile',
                submit,
                busy: busy,
                icon: Icons.shield_moon_rounded,
              ),
              if (widget.existing != null)
                TextButton(
                  onPressed: widget.service.logout,
                  child: const Text('Sign Out'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
