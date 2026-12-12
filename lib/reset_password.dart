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
                'Demande envoyée',
                isLocal
                    ? 'Si ce compte existe, le lien apparaît dans le terminal de l’émulateur Firebase Auth.'
                    : 'Si ce compte existe, tu recevras un e-mail avec un lien de réinitialisation.',
                [
                  ActionButton(
                    'Retour à la connexion',
                    () => Navigator.pop(context),
                  ),
                ],
              )
            : FormBody(
                'Mot de passe oublié ?',
                'Saisis l’adresse utilisée lors de ton inscription.',
                [
                  EmailField(email),
                  const SizedBox(height: 24),
                  ActionButton(
                    'Envoyer le lien',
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
