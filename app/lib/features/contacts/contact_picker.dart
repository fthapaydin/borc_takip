import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import 'contact_form.dart';
import 'contacts_view.dart';

/// Kayıt eklerken cari seçme; listede yoksa buradan eklenir ve seçilmiş olarak döner.
class ContactPicker extends ConsumerWidget {
  const ContactPicker({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final String? id = await push<String>(context, const ContactForm());
    if (id == null) return;
    try {
      final Contact created = await ref.read(ledgerProvider).contact(id);
      if (context.mounted) Navigator.pop(context, created);
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Cari seç')),
    floatingActionButton: FloatingActionButton.extended(
      key: const ValueKey<String>('yeni-cari'),
      onPressed: () => _create(context, ref),
      icon: const Icon(Icons.add),
      label: const Text('Yeni cari'),
    ),
    body: Narrow(child: ContactsView(onPick: (Contact c) => Navigator.pop(context, c))),
  );
}
