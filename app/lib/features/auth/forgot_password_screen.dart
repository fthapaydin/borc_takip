import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state.dart';
import '../../widgets/common.dart';
import 'fields.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _password = TextEditingController();
  String? _resetId;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _send() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      final String id = await ref.read(accountProvider).forgotPassword(_email.text.trim());
      if (mounted) setState(() => _resetId = id);
    });
  }

  void _reset() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      await ref.read(accountProvider).resetPassword(_resetId!, _code.text, _password.text);
      if (!mounted) return;
      showMessage(context, 'Parolanız değişti. Yeni parolanızla giriş yapın.');
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => _resetId == null
      ? AuthLayout(
          form: _form,
          title: 'Parolamı unuttum',
          body: 'E-posta adresinizi yazın, size 6 haneli bir kod gönderelim.',
          children: <Widget>[
            EmailField(_email),
            const SizedBox(height: 20),
            errorLine(),
            BusyButton(label: 'Kod gönder', busy: busy, onPressed: _send),
          ],
        )
      : AuthLayout(
          form: _form,
          title: 'Yeni parola',
          body: '${_email.text.trim()} adresine ait bir hesap varsa kod gönderildi. Kod 15 dakika geçerli.',
          children: <Widget>[
            CodeField(_code),
            const SizedBox(height: 14),
            PasswordField(_password, label: 'Yeni parola', isNew: true),
            const SizedBox(height: 20),
            errorLine(),
            BusyButton(label: 'Parolayı değiştir', busy: busy, onPressed: _reset),
          ],
        );
}
