import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class EmailField extends StatelessWidget {
  const EmailField(this.controller, {super.key});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: const ValueKey<String>('eposta'),
    controller: controller,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autocorrect: false,
    autofillHints: const <String>[AutofillHints.email],
    decoration: const InputDecoration(labelText: 'E-posta'),
    validator: (String? v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(v!.trim()) ? null : 'E-posta adresinizi yazın.',
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField(this.controller, {this.label = 'Parola', this.isNew = false, this.fieldKey = 'parola', super.key});
  final TextEditingController controller;
  final String label;
  final bool isNew;
  final String fieldKey;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: ValueKey<String>(widget.fieldKey),
    controller: widget.controller,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: <String>[widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.isNew ? 'En az 8 karakter' : null,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Parolayı göster' : 'Parolayı gizle',
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
      ),
    ),
    validator: (String? v) {
      if (v!.isEmpty) return 'Parolayı yazın.';
      return widget.isNew && v.length < 8 ? 'Parola en az 8 karakter olmalı.' : null;
    },
  );
}

class CodeField extends StatelessWidget {
  const CodeField(this.controller, {super.key});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: const ValueKey<String>('kod'),
    controller: controller,
    autofocus: true,
    keyboardType: TextInputType.number,
    autofillHints: const <String>[AutofillHints.oneTimeCode],
    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: 6),
    decoration: const InputDecoration(labelText: '6 haneli kod'),
    validator: (String? v) => v!.length == 6 ? null : 'Kod 6 haneli olmalı.',
  );
}

/// Giriş, kayıt ve parola ekranlarının ortak düzeni.
class AuthLayout extends StatelessWidget {
  const AuthLayout({required this.form, required this.title, required this.children, this.body, super.key});
  final GlobalKey<FormState> form;
  final String title;
  final String? body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Navigator.of(context).canPop() ? AppBar() : null,
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, Navigator.of(context).canPop() ? 8 : 72, 24, 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(title, style: Theme.of(context).textTheme.headlineMedium),
                    if (body != null) ...<Widget>[const SizedBox(height: 8), Text(body!)],
                    const SizedBox(height: 28),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
