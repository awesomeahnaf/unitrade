import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import '../widgets.dart';

const _unis = ['Independent University Bangladesh (IUB)', 'AIUB', 'North South University', 'BRAC University', 'Other'];
final _emailRe = RegExp(r'^\S+@\S+\.\S+$');

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final _key = GlobalKey<FormState>();
  final _email = TextEditingController(), _pw = TextEditingController();
  bool _busy = false;
  String? _err;

  Future<void> _go() async {
    if (!_key.currentState!.validate()) return;
    setState(() { _busy = true; _err = null; });
    try {
      await AuthService.login(_email.text.trim(), _pw.text);
    } catch (e) {
      if (mounted) setState(() => _err = AuthService.message(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _key,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('UniTrade', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kGreen)),
                const Text('A trusted campus marketplace', style: TextStyle(color: kMuted)),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: kLime, borderRadius: BorderRadius.circular(16)),
                  child: const Text('Good finds. Great new starts.\nBuy and sell second-hand items with students on your campus.'),
                ),
                const SizedBox(height: 20),
                Text('Welcome back', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email, keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'University email'),
                  validator: (v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : 'Enter a valid email address.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pw, obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                  validator: (v) => (v ?? '').isEmpty ? 'Enter your password.' : null,
                ),
                Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotScreen())),
                        child: const Text('Forgot password?'))),
                ErrorText(_err),
                const SizedBox(height: 8),
                FilledButton(onPressed: _busy ? null : _go,
                    child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Sign in')),
                const SizedBox(height: 8),
                Center(child: TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                    child: const Text('New here? Create account'))),
              ]),
            ),
          ),
        ),
      );
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterState();
}

class _RegisterState extends State<RegisterScreen> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _pw = TextEditingController();
  String _uni = _unis.first;
  bool _busy = false;
  String? _err;

  Future<void> _go() async {
    if (!_key.currentState!.validate()) return;
    setState(() { _busy = true; _err = null; });
    try {
      await AuthService.register(_name.text.trim(), _email.text.trim(), _pw.text, _uni);
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() { _err = AuthService.message(e); _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create account')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _key,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Join your campus circle', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name.' : null),
                const SizedBox(height: 12),
                TextFormField(controller: _email, keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'University email'),
                    validator: (v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : 'Enter a valid email address.'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _uni,
                  decoration: const InputDecoration(labelText: 'University'),
                  items: _unis.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                  onChanged: (v) => setState(() => _uni = v!),
                ),
                const SizedBox(height: 12),
                TextFormField(controller: _pw, obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password (6+ characters)'),
                    validator: (v) => (v ?? '').length < 6 ? 'Use at least 6 characters.' : null),
                ErrorText(_err),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _go, child: const Text('Create account')),
              ]),
            ),
          ),
        ),
      );
}

class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key});
  @override
  State<ForgotScreen> createState() => _ForgotState();
}

class _ForgotState extends State<ForgotScreen> {
  final _email = TextEditingController();
  String? _err;

  Future<void> _send() async {
    if (!_emailRe.hasMatch(_email.text.trim())) {
      setState(() => _err = 'Enter the email you signed up with.');
      return;
    }
    try {
      await AuthService.reset(_email.text.trim());
      if (!mounted) return;
      snack(context, 'Reset link sent. Check your inbox.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _err = AuthService.message(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Forgot your password?', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Enter your university email and we’ll send a reset link.', style: TextStyle(color: kMuted)),
            const SizedBox(height: 16),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'University email')),
            ErrorText(_err),
            const SizedBox(height: 16),
            FilledButton(onPressed: _send, child: const Text('Send reset link')),
          ]),
        ),
      );
}
