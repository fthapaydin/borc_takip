import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import '../../widgets/ledger_parts.dart';
import '../../widgets/live.dart';
import 'debt_edit_form.dart';
import 'payment_form.dart';

class DebtScreen extends ConsumerWidget {
  const DebtScreen(this.id, {super.key});
  final String id;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() work, String done) async {
    try {
      await work();
      if (context.mounted) showMessage(context, done);
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e));
    }
    ref.read(ledgerVersionProvider.notifier).bump();
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final String? reason = await askReason(
      context,
      title: 'Kayıt iptal edilsin mi?',
      body: 'Kayıt silinmez, İptal listesinde kalır. Bu işlem geri alınamaz.',
      action: 'İptal et',
    );
    if (reason != null && context.mounted) await _run(context, ref, () => ref.read(ledgerProvider).cancelDebt(id, reason), 'Kayıt iptal edildi.');
  }

  Future<void> _voidPayment(BuildContext context, WidgetRef ref, DebtDetail d, Payment p) async {
    final String? reason = await askReason(
      context,
      title: 'Ödeme iptal edilsin mi?',
      body: '${d.unit.format(p.amount)} kalan tutara geri eklenir.',
      action: 'İptal et',
    );
    if (reason != null && context.mounted) {
      await _run(context, ref, () => ref.read(ledgerProvider).voidPayment(id, p.id, reason), 'Ödeme iptal edildi.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Live<AsyncValue<DebtDetail>>(debtProvider(id), builder: (BuildContext context, AsyncValue<DebtDetail> value) => _screen(context, ref, value));

  Widget _screen(BuildContext context, WidgetRef ref, AsyncValue<DebtDetail> value) {
    final DebtDetail? debt = value.value;
    final bool editable = debt != null && debt.status != DebtStatus.cancelled;
    return Scaffold(
      appBar: AppBar(
        actions: <Widget>[
          if (editable)
            PopupMenuButton<VoidCallback>(
              tooltip: 'Diğer işlemler',
              onSelected: (VoidCallback action) => action(),
              itemBuilder: (_) => <PopupMenuEntry<VoidCallback>>[
                PopupMenuItem<VoidCallback>(value: () => push<void>(context, DebtEditForm(debt)), child: const Text('Vade ve açıklamayı değiştir')),
                PopupMenuItem<VoidCallback>(value: () => _cancel(context, ref), child: const Text('Kaydı iptal et')),
              ],
            ),
        ],
      ),
      body: Narrow(
        child: AsyncView<DebtDetail>(
          value: value,
          onRetry: () => ref.invalidate(debtProvider(id)),
          builder: (DebtDetail d) => _content(context, ref, d),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, DebtDetail d) {
    final Tones ink = Tones.of(context);
    final Color color = directionColor(context, d.direction);
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(d.contactName, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Text(switch (d.status) {
                DebtStatus.cancelled => '${d.direction.label}, iptal edildi',
                DebtStatus.paid => '${d.direction.label}, kapandı',
                _ => '${d.direction.label}, kalan',
              }, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  d.unit.format(d.isOpen ? d.remaining : d.amount),
                  key: const ValueKey<String>('kalan'),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 34),
                ),
              ),
              if (d.isOpen)
                Text(
                  dueText(d.dueDate),
                  style: TextStyle(color: d.status == DebtStatus.overdue ? ink.late : ink.muted, fontWeight: FontWeight.w500),
                ),
              if (d.cancelReason != null) Text('Neden: ${d.cancelReason}', style: TextStyle(color: ink.muted)),
              if (d.isOpen) ...<Widget>[
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey<String>('odeme-gir'),
                    onPressed: () => push<void>(context, PaymentForm(d)),
                    child: Text(d.direction == Direction.receivable ? 'Tahsilat gir' : 'Ödeme gir'),
                  ),
                ),
              ],
            ],
          ),
        ),
        Sheet(
          children: <Widget>[
            _Line('Toplam', d.unit.format(d.amount)),
            _Line('Ödenen', d.unit.format(d.paid)),
            _Line('Vade', d.dueDate == null ? 'Belli değil' : longDate(d.dueDate!)),
            _Line('Kayıt tarihi', longDate(d.issueDate)),
            if (d.description != null) _Line('Açıklama', d.description!),
          ],
        ),
        const SectionTitle('Ödemeler'),
        if (d.payments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('Henüz ödeme yok.', style: TextStyle(color: ink.muted)),
          )
        else
          Sheet(children: <Widget>[for (final Payment p in d.payments) _paymentRow(context, ref, d, p)]),
        const SectionTitle('Geçmiş'),
        Sheet(
          children: <Widget>[
            for (final HistoryEntry h in d.history)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(h.describe(d.unit)),
                    Text(dateTimeText(h.at), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _paymentRow(BuildContext context, WidgetRef ref, DebtDetail d, Payment p) {
    final bool voided = p.voidReason != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 6, 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  d.unit.format(p.amount),
                  style: TextStyle(fontWeight: FontWeight.w600, decoration: voided ? TextDecoration.lineThrough : null),
                ),
                Text(
                  <String>[longDate(p.paidOn), if (p.note != null) p.note!, if (voided) 'İptal: ${p.voidReason}'].join(', '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (!voided && d.status != DebtStatus.cancelled)
            TextButton(onPressed: () => _voidPayment(context, ref, d, p), child: const Text('İptal et'))
          else
            const SizedBox(height: 48),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 110,
          child: Text(label, style: TextStyle(color: Tones.of(context).muted)),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}
