import 'package:flutter/material.dart';
import 'auth_fields.dart';
import 'auth_service.dart';
import 'ui.dart';

class ResetPassword extends StatefulWidget {
  const ResetPassword(this.service, this.initialEmail, {super.key});
  final AuthService service;
  final String initialEmail;
  @override
  State<ResetPassword> createState() => _ResetPasswordState();
}

class _ResetPasswordState extends State<ResetPassword> {
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(text: widget.initialEmail);
  bool busy = false, done = false;

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await widget.service.reset(email.text);
      if (mounted) setState(() => done = true);
    } catch (e) {
      if (mounted) message(context, authMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Mark()),
    body: SafeArea(
      child: Form(
        key: form,
        child: done
            ? FormBody(
                'Grace Dispatched',
                isLocal
                    ? 'If this account exists, the reset link appears in the local Firebase Auth emulator terminal.'
                    : 'If this account exists, you will receive an email with a password reset link.',
                [
                  ActionButton(
                    'Return to Sign In',
                    () => Navigator.pop(context),
                  ),
                ],
              )
            : FormBody(
                'Forgot Password?',
                'Enter the email address used when forging your account.',
                [
                  EmailField(email),
                  const SizedBox(height: 24),
                  ActionButton(
                    'Send Reset Link',
                    submit,
                    busy: busy,
                    icon: Icons.mail_outline_rounded,
                  ),
                ],
              ),
      ),
    ),
  );
}
