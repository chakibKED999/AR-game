import 'package:flutter/material.dart';
import 'auth_fields.dart';
import 'auth_service.dart';
import 'reset_password.dart';
import 'signup_page.dart';
import 'ui.dart';

class LoginPage extends StatefulWidget {
  const LoginPage(this.service, {super.key});
  final AuthService service;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  Future<void> signIn() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await widget.service.login(email.text, password.text);
    } catch (e) {
      if (mounted) message(context, authMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CenterPage(
      width: 510,
      child: AutofillGroup(
        child: Form(
          key: form,
          child: ListView(
            padding: EdgeInsets.zero,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Stack(
                children: [
                  const Scene(ratio: 1.38),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
                      child: const Mark(size: 30),
                    ),
                  ),
                ],
              ),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(24, 0, 24, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('À toi de jouer', style: type(31, weight: 800)),
                    const SizedBox(height: 7),
                    Text(
                      'Transforme les objets autour de toi en constellations.',
                      style: type(15, color: muted),
                    ),
                    const SizedBox(height: 25),
                    EmailField(email),
                    const SizedBox(height: 14),
                    PasswordField(password, submit: signIn),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ResetPassword(widget.service, email.text),
                                ),
                              ),
                        child: const Text('Mot de passe oublié ?'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ActionButton(
                      'Se connecter',
                      signIn,
                      busy: busy,
                      icon: Icons.arrow_forward_rounded,
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.center,
                        children: [
                          Text(
                            'Pas encore de compte ?',
                            style: type(14, color: muted),
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          SignupPage(widget.service),
                                    ),
                                  ),
                            child: const Text('Créer un compte'),
                          ),
                        ],
                      ),
                    ),
                    if (isLocal)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            'Mode local  •  Comptes de test uniquement',
                            textAlign: TextAlign.center,
                            style: type(11, color: muted),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
