import 'package:flutter/material.dart';
import 'auth_fields.dart';
import 'auth_service.dart';
import 'reset_password.dart';
import 'signup_page.dart';
import 'ui.dart';

class LoginPage extends StatefulWidget {
  const LoginPage(this.service, {super.key, this.onHostChanged});
  final AuthService service;
  final ValueChanged<String>? onHostChanged;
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

  Future<void> configureWifiHost() async {
    final controller = TextEditingController(text: ServerConfig.host);
    bool scanning = false;
    String? scanNote;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: panel,
          title: Text('Local Wi-Fi Host', style: type(18, weight: 800, color: brightGold, serif: true)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Use 127.0.0.1 over USB, or enter the host PC LAN IP (e.g. 192.168.1.25) for Wi-Fi co-op.',
                style: type(13, color: muted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Server IP / Host',
                  prefixIcon: Icon(Icons.wifi_rounded),
                ),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                icon: scanning
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar_rounded),
                label: Text(scanning ? 'Scanning Wi-Fi...' : 'Auto-Discover Host on Wi-Fi'),
                onPressed: scanning
                    ? null
                    : () async {
                        setDialog(() {
                          scanning = true;
                          scanNote = null;
                        });
                        final found = await ServerConfig.discoverLanHost();
                        if (!ctx.mounted) return;
                        setDialog(() {
                          scanning = false;
                          if (found != null) {
                            controller.text = found;
                            scanNote = 'Found host at $found';
                          } else {
                            scanNote = 'No host PC responded on UDP 18001. Enter IP manually.';
                          }
                        });
                      },
              ),
              if (scanNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(scanNote!, style: type(12, color: gold)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final host = controller.text.trim();
                Navigator.pop(ctx);
                if (host.isNotEmpty) widget.onHostChanged?.call(host);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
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
                  const Scene(ratio: 1.42),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
                      child: const Mark(size: 28),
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
                    Text(
                      'Arise, Tarnished',
                      style: type(29, weight: 800, color: brightGold, serif: true),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Step into the Eclipse. Hunt AR bosses alone or with allies over local Wi-Fi.',
                      style: type(14, color: muted),
                    ),
                    const SizedBox(height: 22),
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
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ActionButton(
                      'Enter the Lands Between',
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
                            'New Tarnished?',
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
                            child: const Text('Create Account'),
                          ),
                        ],
                      ),
                    ),
                    if (isLocal)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: TextButton.icon(
                            onPressed: busy ? null : configureWifiHost,
                            icon: const Icon(Icons.wifi_rounded, size: 17),
                            label: Text(
                              'Server: ${ServerConfig.host}  •  Configure Wi-Fi',
                              style: type(12, color: muted),
                            ),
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
