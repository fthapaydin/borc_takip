import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state.dart';
import '../../widgets/common.dart';
import 'fields.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _firm = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  String? _registrationId;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[_name, _firm, _email, _password, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  void _register() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      final String id = await ref
          .read(accountProvider)
          .register(fullName: _name.text.trim(), firmName: _firm.text.trim(), email: _email.text.trim(), password: _password.text);
      if (mounted) setState(() => _registrationId = id);
    });
  }

  void _verify() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      await ref.read(accountProvider).verifyRegistration(_registrationId!, _code.text);
      TextInput.finishAutofillContext();
      ref.read(sessionProvider.notifier).signedIn();
    });
  }

  String? _required(String? v) => v!.trim().isEmpty ? 'Bu alanı doldurun.' : null;

  @override
  Widget build(BuildContext context) {
    if (_registrationId != null) {
      return AuthLayout(
        form: _form,
        title: 'E-postanıza bakın',
        body: '${_email.text.trim()} adresine 6 haneli bir kod gönderdik. Kod 15 dakika geçerli.',
        children: <Widget>[
          CodeField(_code),
          const SizedBox(height: 20),
          errorLine(),
          BusyButton(label: 'Hesabı aç', busy: busy, onPressed: _verify),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() {
              _registrationId = null;
              error = null;
              _code.clear();
            }),
            child: const Text('Kod gelmedi, bilgileri düzelt'),
          ),
        ],
      );
    }
    return AuthLayout(
      form: _form,
      title: 'Hesap aç',
      children: <Widget>[
        TextFormField(
          key: const ValueKey<String>('adsoyad'),
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const <String>[AutofillHints.name],
          decoration: const InputDecoration(labelText: 'Adınız soyadınız'),
          validator: _required,
        ),
        const SizedBox(height: 14),
        TextFormField(
          key: const ValueKey<String>('firma'),
          controller: _firm,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const <String>[AutofillHints.organizationName],
          decoration: const InputDecoration(labelText: 'Firma adı'),
          validator: _required,
        ),
        const SizedBox(height: 14),
        EmailField(_email),
        const SizedBox(height: 14),
        PasswordField(_password, isNew: true),
        const SizedBox(height: 24),
        errorLine(),
        BusyButton(label: 'Devam et', busy: busy, onPressed: _register),
      ],
    );
  }
}
