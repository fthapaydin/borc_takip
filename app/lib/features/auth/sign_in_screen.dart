import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state.dart';
import '../../widgets/common.dart';
import 'fields.dart';
import 'forgot_password_screen.dart';
import 'sign_up_screen.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({this.expired = false, super.key});
  final bool expired;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      await ref.read(accountProvider).login(_email.text.trim(), _password.text);
      TextInput.finishAutofillContext();
      ref.read(sessionProvider.notifier).signedIn();
    });
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
    form: _form,
    title: ref.watch(brandProvider),
    body: widget.expired
        ? 'Oturumunuz kapandı. Devam etmek için tekrar giriş yapın.'
        : 'Kimden ne alacaksınız, kime ne ödeyeceksiniz, hepsi bir arada.',
    children: <Widget>[
      EmailField(_email),
      const SizedBox(height: 14),
      PasswordField(_password),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(onPressed: () => push<void>(context, const ForgotPasswordScreen()), child: const Text('Parolamı unuttum')),
      ),
      const SizedBox(height: 8),
      errorLine(),
      BusyButton(label: 'Giriş yap', busy: busy, onPressed: _signIn),
      const SizedBox(height: 12),
      OutlinedButton(onPressed: () => push<void>(context, const SignUpScreen()), child: const Text('Hesap aç')),
    ],
  );
}
