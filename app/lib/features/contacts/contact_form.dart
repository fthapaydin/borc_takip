import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';

/// Yeni caride kaydedilen numarayla kapanır.
class ContactForm extends ConsumerStatefulWidget {
  const ContactForm({this.contact, super.key});
  final Contact? contact;

  @override
  ConsumerState<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<ContactForm> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final String _requestId = const Uuid().v4();
  late final TextEditingController _name = TextEditingController(text: widget.contact?.name);
  late final TextEditingController _phone = TextEditingController(text: widget.contact?.phone);
  late final TextEditingController _note = TextEditingController(text: widget.contact?.note);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      final String? id = widget.contact?.id;
      String? created;
      if (id == null) {
        created = await ref.read(ledgerProvider).addContact(_requestId, name: _name.text, phone: _phone.text, note: _note.text);
      } else {
        await ref.read(ledgerProvider).updateContact(id, name: _name.text, phone: _phone.text, note: _note.text);
      }
      ref.read(ledgerVersionProvider.notifier).bump();
      if (mounted) Navigator.pop(context, created);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.contact == null ? 'Cari ekle' : 'Cariyi düzenle')),
    body: Narrow(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            TextFormField(
              key: const ValueKey<String>('cari-ad'),
              controller: _name,
              autofocus: widget.contact == null,
              maxLength: 120,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Kişi ya da firma adı', counterText: ''),
              validator: (String? v) => v!.trim().isEmpty ? 'Adı yazın.' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              maxLength: 30,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Telefon (isteğe bağlı)', counterText: ''),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _note,
              maxLength: 1000,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', counterText: '', alignLabelWithHint: true),
            ),
            const SizedBox(height: 24),
            errorLine(),
            BusyButton(label: 'Kaydet', busy: busy, onPressed: _save),
          ],
        ),
      ),
    ),
  );
}
