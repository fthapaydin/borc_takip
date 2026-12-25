import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import '../../widgets/ledger_parts.dart';
import '../../widgets/live.dart';
import '../due/due_view.dart';

class SummaryView extends ConsumerWidget {
  const SummaryView({required this.onShowDue, super.key});
  final void Function(DueFilter) onShowDue;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Live<AsyncValue<Summary>>(summaryProvider, builder: (BuildContext context, AsyncValue<Summary> value) => _content(context, ref, value));

  Widget _content(BuildContext context, WidgetRef ref, AsyncValue<Summary> value) => AsyncView<Summary>(
    value: value,
    onRetry: () => ref.invalidate(summaryProvider),
    builder: (Summary s) => RefreshIndicator(
      onRefresh: () => ref.refresh(summaryProvider.future),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(ref.watch(profileProvider).value?.firmName ?? '', style: Theme.of(context).textTheme.headlineSmall),
                Text(longDate(today()), style: TextStyle(color: Tones.of(context).muted)),
              ],
            ),
          ),
          TwoColumns(
            balances: s.totals,
            onTap: (Direction d) => onShowDue(DueFilter(direction: d)),
          ),
          if (s.isEmpty)
            const EmptyNote(
              title: 'Defteriniz boş',
              body: 'İlk alacağınızı ya da borcunuzu "Kayıt ekle" ile girin. Vadesi gelince telefonunuza bildirim gelir.',
            )
          else ...<Widget>[
            ..._section(context, 'Geciken', s.overdue, s.overdueCount, 'overdue', color: Tones.of(context).late),
            ..._section(context, 'Bugün', s.dueToday, s.todayCount, 'today', emptyText: 'Bugün vadesi gelen kayıt yok.'),
            ..._section(context, 'Önümüzdeki 7 gün', s.week, s.weekCount, 'open'),
          ],
        ],
      ),
    ),
  );

  List<Widget> _section(BuildContext context, String title, List<Debt> debts, int count, String status, {String? emptyText, Color? color}) {
    if (debts.isEmpty && emptyText == null) return const <Widget>[];
    return <Widget>[
      SectionTitle(title, trailing: count == 0 ? null : '$count kayıt', color: color),
      if (debts.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(emptyText!, style: TextStyle(color: Tones.of(context).muted)),
        )
      else
        Sheet(
          children: <Widget>[
            for (final Debt d in debts) DebtRow(d),
            if (count > debts.length)
              TextButton(
                onPressed: () => onShowDue(DueFilter(status: status)),
                child: Text('Tümünü göster ($count)'),
              ),
          ],
        ),
    ];
  }
}
