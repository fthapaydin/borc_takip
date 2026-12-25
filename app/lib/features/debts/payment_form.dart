import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/amount_field.dart';
import '../../widgets/common.dart';
import '../../widgets/date_field.dart';

class PaymentForm extends ConsumerStatefulWidget {
  const PaymentForm(this.debt, {super.key});
  final Debt debt;

  @override
  ConsumerState<PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<PaymentForm> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final String _requestId = const Uuid().v4();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  DateTime _paidOn = today();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    submit(() async {
      await ref
          .read(ledgerProvider)
          .addPayment(_requestId, widget.debt.id, amount: widget.debt.unit.parse(_amount.text)!, paidOn: _paidOn, note: _note.text);
      ref.read(ledgerVersionProvider.notifier).bump();
      if (!mounted) return;
      showMessage(context, 'Ödeme kaydedildi.');
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final Debt d = widget.debt;
    return Scaffold(
      appBar: AppBar(title: Text(d.direction == Direction.receivable ? 'Tahsilat gir' : 'Ödeme gir')),
      body: Narrow(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: <Widget>[
              Text('${d.contactName}, kalan ${d.unit.format(d.remaining)}'),
              if (d.unit.isGold) ...<Widget>[const SizedBox(height: 4), const Text('₺ ile ödendiyse karşılığı olan gramı girin.')],
              const SizedBox(height: 18),
              AmountField(
                controller: _amount,
                unit: d.unit,
                autofocus: true,
                max: d.remaining,
                maxMessage: 'Kalan ${d.unit.format(d.remaining)}, daha fazlası girilemez.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => _amount.text = d.unit.formatNumber(d.remaining), child: const Text('Kalanın tamamı')),
              ),
              const SizedBox(height: 6),
              DateField(label: 'Tarih', value: _paidOn, last: today(), onChanged: (DateTime v) => setState(() => _paidOn = v)),
              const SizedBox(height: 14),
              TextFormField(
                controller: _note,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Not (isteğe bağlı)',
                  hintText: d.unit.isGold ? 'Ör. ₺ tutarı' : 'Ör. havale, nakit, çek',
                  counterText: '',
                ),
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
}
