/*
Commentary for this file

LoginPage and RegisterPage, mapped from auth/login.php and auth/register.php. Registration always creates a customer.
Client-side validation mirrors the JavaScript of the web form, and the repository repeats the checks (the server-side
equivalent). A successful login only pops the page: the root widget swaps to the role shell by listening to session.
The demo accounts panel exists only because the database is seeded for the course project; remove it for release.
*/

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../state/session.dart';
import 'widgets.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    Map<String, Object?>? user;
    final ok = await guard(context, () async {
      user = await repo.login(_email.text, _pass.text);
      return null;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    final u = user;
    if (ok && u != null) {
      session.signIn(u);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: _hide,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Password',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _submit, child: const Text('Masuk')),
        TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegisterPage())),
          child: const Text('Belum punya akun? Daftar sebagai pembeli'),
        ),
        const SizedBox(height: 16),
        const ExpansionTile(
          title: Text('Akun demo', style: TextStyle(fontSize: 13)),
          childrenPadding: EdgeInsets.all(12),
          expandedAlignment: Alignment.centerLeft,
          children: [
            Text('owner@ygga.test / Owner123!\nstaff@ygga.test / Staff123!\ncustomer@ygga.test / Customer123!',
                style: TextStyle(fontSize: 12)),
          ],
        ),
      ]),
    );
  }
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _hp = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _errors;

  @override
  void dispose() {
    for (final c in [_nama, _email, _hp, _pass, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final msgs = <String>[];
    if (_nama.text.trim().isEmpty) msgs.add('Nama lengkap wajib diisi.');
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) msgs.add('Format email tidak valid.');
    if (!RegExp(r'^[0-9+][0-9\s\-]{7,18}$').hasMatch(_hp.text.trim())) msgs.add('Nomor HP tidak valid.');
    if (_pass.text.length < 8) msgs.add('Password minimal 8 karakter.');
    if (_pass.text != _confirm.text) msgs.add('Konfirmasi password tidak sama.');
    if (msgs.isNotEmpty) {
      setState(() => _errors = msgs.join('\n'));
      return;
    }
    setState(() {
      _busy = true;
      _errors = null;
    });
    try {
      await repo.register(
        nama: _nama.text,
        email: _email.text,
        noHp: _hp.text,
        password: _pass.text,
        confirm: _confirm.text,
      );
      if (!mounted) return;
      toast(context, 'Registrasi berhasil. Silakan login.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _errors = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {bool obscure = false, TextInputType? type, int? max}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: obscure,
        keyboardType: type,
        maxLength: max,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), counterText: ''),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Registrasi Pembeli')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_errors != null) InfoBanner(_errors!, color: const Color(0xFFF8D7DA)),
        _field(_nama, 'Nama lengkap', max: 100),
        _field(_email, 'Email', type: TextInputType.emailAddress, max: 100),
        _field(_hp, 'Nomor HP / WhatsApp', type: TextInputType.phone, max: 20),
        _field(_pass, 'Password (min. 8 karakter)', obscure: true),
        _field(_confirm, 'Konfirmasi password', obscure: true),
        FilledButton(style: yellowButton, onPressed: _busy ? null : _submit, child: const Text('Daftar')),
      ]),
    );
  }
}
