import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import '../../widgets/date_field.dart';

/// Yalnızca vade ve açıklama değişir; tutar yanlışsa kayıt iptal edilir (KYT-5).
class DebtEditForm extends ConsumerStatefulWidget {
  const DebtEditForm(this.debt, {super.key});
  final Debt debt;

  @override
  ConsumerState<DebtEditForm> createState() => _DebtEditFormState();
}

class _DebtEditFormState extends ConsumerState<DebtEditForm> with SubmitState {
  late DateTime? _dueDate = widget.debt.dueDate;
  late final TextEditingController _description = TextEditingController(text: widget.debt.description);

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _save() => submit(() async {
    await ref.read(ledgerProvider).updateDebt(widget.debt.id, dueDate: _dueDate, description: _description.text);
    ref.read(ledgerVersionProvider.notifier).bump();
    if (mounted) Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Vade ve açıklama')),
    body: Narrow(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          DateField(
            label: 'Vade',
            value: _dueDate,
            first: widget.debt.issueDate,
            emptyText: 'Belli değil',
            onChanged: (DateTime d) => setState(() => _dueDate = d),
            onClear: () => setState(() => _dueDate = null),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _description,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Açıklama', counterText: ''),
          ),
          const SizedBox(height: 24),
          errorLine(),
          BusyButton(label: 'Kaydet', busy: busy, onPressed: _save),
        ],
      ),
    ),
  );
}
