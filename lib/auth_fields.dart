import 'package:flutter/material.dart';
import 'ui.dart';

class EmailField extends StatelessWidget {
  const EmailField(this.controller, {super.key});
  final TextEditingController controller;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofillHints: const [AutofillHints.email],
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autocorrect: false,
    decoration: const InputDecoration(
      labelText: 'Adresse e-mail',
      prefixIcon: Icon(Icons.alternate_email_rounded),
    ),
    validator: (s) =>
        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s?.trim() ?? '')
        ? null
        : 'Saisis une adresse e-mail valide.',
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField(
    this.controller, {
    super.key,
    this.newAccount = false,
    this.submit,
  });
  final TextEditingController controller;
  final bool newAccount;
  final VoidCallback? submit;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool hidden = true;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: hidden,
    enableSuggestions: false,
    autocorrect: false,
    onFieldSubmitted: (_) => widget.submit?.call(),
    autofillHints: [
      widget.newAccount ? AutofillHints.newPassword : AutofillHints.password,
    ],
    decoration: InputDecoration(
      labelText: 'Mot de passe',
      prefixIcon: const Icon(Icons.lock_outline_rounded),
      suffixIcon: IconButton(
        onPressed: () => setState(() => hidden = !hidden),
        tooltip: hidden ? 'Afficher' : 'Masquer',
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
    validator: (s) {
      if (s == null || s.isEmpty) return 'Saisis ton mot de passe.';
      return widget.newAccount && s.length < 6
          ? 'Utilise au moins 6 caractères.'
          : null;
    },
  );
}

class NameField extends StatelessWidget {
  const NameField(this.controller, this.label, {super.key});
  final TextEditingController controller;
  final String label;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    textCapitalization: TextCapitalization.words,
    textInputAction: TextInputAction.next,
    maxLength: 35,
    decoration: InputDecoration(
      labelText: label,
      counterText: '',
      prefixIcon: const Icon(Icons.person_outline_rounded),
    ),
    validator: (s) =>
        s == null || s.trim().isEmpty ? 'Champ obligatoire.' : null,
  );
}

class FormBody extends StatelessWidget {
  const FormBody(this.title, this.subtitle, this.fields, {super.key});
  final String title, subtitle;
  final List<Widget> fields;
  @override
  Widget build(BuildContext context) => CenterPage(
    width: 490,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      children: [
        Text(title, style: type(29, weight: 800)),
        const SizedBox(height: 10),
        Text(subtitle, style: type(15, color: muted)),
        const SizedBox(height: 28),
        ...fields,
      ],
    ),
  );
}
