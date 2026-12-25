import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import '../../widgets/ledger_parts.dart';
import '../../widgets/paged_list.dart';

@immutable
class DueFilter {
  const DueFilter({this.status = 'open', this.direction});
  final String status;
  final Direction? direction;

  @override
  bool operator ==(Object other) => other is DueFilter && other.status == status && other.direction == direction;
  @override
  int get hashCode => Object.hash(status, direction);
}

const Map<String, String> _statuses = <String, String>{
  'open': 'Açık',
  'today': 'Bugün',
  'overdue': 'Geciken',
  'paid': 'Kapanan',
  'cancelled': 'İptal',
};

class DueView extends ConsumerWidget {
  const DueView({required this.filter, required this.onFilter, super.key});
  final DueFilter filter;
  final ValueChanged<DueFilter> onFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
        child: Text('Vadeler', style: Theme.of(context).textTheme.headlineSmall),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SegmentedButton<Direction?>(
          showSelectedIcon: false,
          segments: <ButtonSegment<Direction?>>[
            const ButtonSegment<Direction?>(value: null, label: Text('Tümü')),
            for (final Direction d in Direction.values) ButtonSegment<Direction?>(value: d, label: Text(d.label)),
          ],
          selected: <Direction?>{filter.direction},
          onSelectionChanged: (Set<Direction?> s) => onFilter(DueFilter(status: filter.status, direction: s.first)),
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: Row(
          children: <Widget>[
            for (final MapEntry<String, String>(key: String status, value: String label) in _statuses.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: filter.status == status,
                  onSelected: (_) => onFilter(DueFilter(status: status, direction: filter.direction)),
                ),
              ),
          ],
        ),
      ),
      const Divider(),
      Expanded(
        child: PagedList<Debt>(
          source: filter,
          version: ref.watch(ledgerVersionProvider),
          fetch: (String? after) => ref.read(ledgerProvider).debts(status: filter.status, direction: filter.direction, after: after),
          row: DebtRow.new,
          empty: EmptyNote(
            title: switch (filter.status) {
              'today' => 'Bugün vadesi gelen kayıt yok',
              'overdue' => 'Geciken kayıt yok',
              'paid' => 'Kapanan kayıt yok',
              'cancelled' => 'İptal edilen kayıt yok',
              _ => 'Açık kayıt yok',
            },
          ),
        ),
      ),
    ],
  );
}
