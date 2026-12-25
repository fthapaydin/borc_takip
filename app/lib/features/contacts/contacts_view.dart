import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import '../../widgets/ledger_parts.dart';
import '../../widgets/paged_list.dart';
import 'contact_screen.dart';

/// `onPick` verilirse seçim listesi olarak çalışır.
class ContactsView extends ConsumerStatefulWidget {
  const ContactsView({this.onPick, super.key});
  final ValueChanged<Contact>? onPick;

  @override
  ConsumerState<ContactsView> createState() => _ContactsViewState();
}

class _ContactsViewState extends ConsumerState<ContactsView> {
  final TextEditingController _search = TextEditingController();
  Timer? _wait;
  String _query = '';
  bool _archived = false;

  @override
  void dispose() {
    _wait?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 300), () => setState(() => _query = text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final bool picking = widget.onPick != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!picking)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 6),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(_archived ? 'Arşiv' : 'Cariler', style: Theme.of(context).textTheme.headlineSmall)),
                TextButton(onPressed: () => setState(() => _archived = !_archived), child: Text(_archived ? 'Carilere dön' : 'Arşiv')),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: TextField(
            key: const ValueKey<String>('cari-ara'),
            controller: _search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(hintText: 'Ad ya da telefon ara', prefixIcon: Icon(Icons.search)),
          ),
        ),
        const Divider(),
        Expanded(
          child: PagedList<Contact>(
            source: (_query, _archived),
            version: ref.watch(ledgerVersionProvider),
            fetch: (String? after) => ref.read(ledgerProvider).contacts(search: _query, archived: _archived, after: after),
            row: (Contact c) => _ContactRow(c, onTap: () => picking ? widget.onPick!(c) : push<void>(context, ContactScreen(c.id))),
            empty: _query.isNotEmpty
                ? EmptyNote(title: '"$_query" bulunamadı')
                : _archived
                ? const EmptyNote(title: 'Arşiv boş')
                : const EmptyNote(title: 'Henüz cari yok', body: 'Alacağınız ya da borcunuz olan kişi ve firmaları buraya ekleyin.'),
          ),
        ),
      ],
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow(this.contact, {required this.onTap});
  final Contact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Tones.of(context).sheet,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: SplitRow(
          left: Text(
            contact.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          right: contact.balances.isEmpty
              ? Text('Açık kayıt yok', style: TextStyle(color: Tones.of(context).muted, fontSize: 13))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (final Balance b in contact.balances)
                      Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: '${b.direction.label}  ',
                              style: TextStyle(color: directionColor(context, b.direction), fontSize: 13, fontWeight: FontWeight.w500),
                            ),
                            TextSpan(
                              text: b.unit.format(b.remaining),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    ),
  );
}
