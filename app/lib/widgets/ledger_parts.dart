import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../features/debts/debt_screen.dart';
import 'common.dart';

Color directionColor(BuildContext context, Direction d) => d == Direction.receivable ? Tones.of(context).receivable : Tones.of(context).payable;

/// Defterin iki sütunu: solda alacak, sağda borç. Toplamın altındaki çift çizgi muhasebedeki
/// "hesap burada kapanır" işaretidir. Birimler toplanmadan alt alta yazılır (KYT-4).
class TwoColumns extends StatelessWidget {
  const TwoColumns({required this.balances, this.onTap, super.key});
  final List<Balance> balances;
  final void Function(Direction)? onTap;

  @override
  Widget build(BuildContext context) {
    final Tones ink = Tones.of(context);
    return Material(
      color: ink.sheet,
      shape: Border.symmetric(horizontal: BorderSide(color: ink.rule)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: _column(context, Direction.receivable)),
            VerticalDivider(width: 1, thickness: 1, color: ink.rule),
            Expanded(child: _column(context, Direction.payable)),
          ],
        ),
      ),
    );
  }

  Widget _column(BuildContext context, Direction direction) {
    final List<Balance> rows = balances.where((Balance b) => b.direction == direction).toList();
    final Color color = directionColor(context, direction);
    final Color rule = Tones.of(context).rule;
    return InkWell(
      onTap: onTap == null ? null : () => onTap!(direction),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              direction.label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty) Text('Yok', style: TextStyle(color: Tones.of(context).muted, fontSize: 18)),
            for (final Balance b in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                // Büyük tutar sütuna sığmazsa bölünmez, küçülür
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(b.unit.format(b.remaining), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
                ),
              ),
            const Spacer(),
            const SizedBox(height: 8),
            Divider(color: rule),
            const SizedBox(height: 2),
            Divider(color: rule),
          ],
        ),
      ),
    );
  }
}

/// Listelerde tek kayıt: solda cari ve vade, sağda kalan tutar ve yönü.
class DebtRow extends StatelessWidget {
  const DebtRow(this.debt, {this.showContact = true, super.key});
  final Debt debt;
  final bool showContact;

  @override
  Widget build(BuildContext context) {
    final Tones ink = Tones.of(context);
    final String title = showContact ? debt.contactName : (debt.description ?? '${longDate(debt.issueDate)} tarihli kayıt');
    final (String subtitle, Color subtitleColor) = switch (debt.status) {
      DebtStatus.paid => ('Kapandı', ink.muted),
      DebtStatus.cancelled => ('İptal edildi', ink.muted),
      DebtStatus.overdue => (dueText(debt.dueDate), ink.late),
      _ => (dueText(debt.dueDate), ink.muted),
    };
    return Material(
      color: ink.sheet,
      child: InkWell(
        onTap: () => push<void>(context, DebtScreen(debt.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: SplitRow(
            left: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(color: subtitleColor, fontSize: 13)),
              ],
            ),
            right: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(debt.unit.format(debt.isOpen ? debt.remaining : debt.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  debt.direction.label,
                  style: TextStyle(color: directionColor(context, debt.direction), fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
