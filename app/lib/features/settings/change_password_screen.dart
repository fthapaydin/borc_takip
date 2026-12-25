import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state.dart';
import '../../widgets/common.dart';
import '../auth/fields.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      await ref.read(accountProvider).changePassword(_current.text, _next.text);
      if (!mounted) return;
      showMessage(context, 'Parolanız değişti. Diğer cihazlardaki oturumlar kapatıldı.');
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Parolayı değiştir')),
    body: Narrow(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            PasswordField(_current, label: 'Şu anki parola', fieldKey: 'eski-parola'),
            const SizedBox(height: 14),
            PasswordField(_next, label: 'Yeni parola', isNew: true),
            const SizedBox(height: 24),
            errorLine(),
            BusyButton(label: 'Kaydet', busy: busy, onPressed: _save),
          ],
        ),
      ),
    ),
  );
}
