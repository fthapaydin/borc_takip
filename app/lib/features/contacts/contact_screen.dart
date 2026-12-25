import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import '../../widgets/ledger_parts.dart';
import '../../widgets/live.dart';
import '../../widgets/paged_list.dart';
import '../debts/debt_form.dart';
import 'contact_form.dart';

class ContactScreen extends ConsumerStatefulWidget {
  const ContactScreen(this.id, {super.key});
  final String id;

  @override
  ConsumerState<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends ConsumerState<ContactScreen> {
  String _status = 'open';

  Future<void> _archive(Contact c) async {
    try {
      await ref.read(ledgerProvider).archiveContact(c.id, archived: !c.archived);
      ref.read(ledgerVersionProvider.notifier).bump();
      if (mounted) showMessage(context, c.archived ? 'Cari arşivden çıkarıldı.' : 'Cari arşivlendi.');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Live<AsyncValue<Contact>>(contactProvider(widget.id), builder: _screen);

  Widget _screen(BuildContext context, AsyncValue<Contact> value) {
    final Contact? contact = value.value;
    return Scaffold(
      appBar: AppBar(
        actions: <Widget>[
          if (contact != null)
            PopupMenuButton<VoidCallback>(
              tooltip: 'Diğer işlemler',
              onSelected: (VoidCallback action) => action(),
              itemBuilder: (_) => <PopupMenuEntry<VoidCallback>>[
                PopupMenuItem<VoidCallback>(
                  value: () => push<String>(context, ContactForm(contact: contact)),
                  child: const Text('Düzenle'),
                ),
                PopupMenuItem<VoidCallback>(value: () => _archive(contact), child: Text(contact.archived ? 'Arşivden çıkar' : 'Arşivle')),
              ],
            ),
        ],
      ),
      floatingActionButton: contact == null || contact.archived
          ? null
          : FloatingActionButton.extended(
              onPressed: () => push<void>(context, DebtForm(contact: contact)),
              icon: const Icon(Icons.add),
              label: const Text('Kayıt ekle'),
            ),
      body: Narrow(
        child: AsyncView<Contact>(
          value: value,
          onRetry: () => ref.invalidate(contactProvider(widget.id)),
          builder: (Contact c) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(c.name, style: Theme.of(context).textTheme.headlineSmall),
                    if (c.archived) Text('Arşivde', style: TextStyle(color: Tones.of(context).muted)),
                    if (c.phone != null) SelectableText(c.phone!),
                    if (c.note != null)
                      Text(
                        c.note!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Tones.of(context).muted),
                      ),
                  ],
                ),
              ),
              TwoColumns(balances: c.balances),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Wrap(
                  spacing: 8,
                  children: <Widget>[
                    for (final (String status, String label) in const <(String, String)>[
                      ('open', 'Açık'),
                      ('paid', 'Kapanan'),
                      ('cancelled', 'İptal'),
                    ])
                      ChoiceChip(label: Text(label), selected: _status == status, onSelected: (_) => setState(() => _status = status)),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: PagedList<Debt>(
                  source: _status,
                  fetch: (String? after) => ref.read(ledgerProvider).debts(status: _status, contactId: c.id, after: after),
                  row: (Debt d) => DebtRow(d, showContact: false),
                  empty: const EmptyNote(title: 'Burada kayıt yok'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
