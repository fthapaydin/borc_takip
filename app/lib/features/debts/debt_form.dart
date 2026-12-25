import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/amount_field.dart';
import '../../widgets/common.dart';
import '../../widgets/date_field.dart';
import '../contacts/contact_picker.dart';

class DebtForm extends ConsumerStatefulWidget {
  const DebtForm({this.contact, super.key});
  final Contact? contact;

  @override
  ConsumerState<DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<DebtForm> with SubmitState {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final String _requestId = const Uuid().v4();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _description = TextEditingController();
  late Contact? _contact = widget.contact;
  bool _contactMissing = false;
  Direction _direction = Direction.receivable;
  Unit _unit = Unit.tryLira;
  DateTime _issueDate = today();
  DateTime? _dueDate = addDays(today(), 30);

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    final Contact? c = await push<Contact>(context, const ContactPicker());
    if (c != null) {
      setState(() {
        _contact = c;
        _contactMissing = false;
      });
    }
  }

  void _setUnit(Unit unit) => setState(() {
    // Lirada iki, gramda üç hane var; fazla hane yeni birimde kalmasın
    if (unit.parse(_amount.text) == null) _amount.clear();
    _unit = unit;
  });

  void _save() {
    final bool valid = _form.currentState!.validate();
    setState(() => _contactMissing = _contact == null);
    if (!valid || _contact == null) return;
    submit(() async {
      await ref
          .read(ledgerProvider)
          .addDebt(
            _requestId,
            contactId: _contact!.id,
            direction: _direction,
            unit: _unit,
            amount: _unit.parse(_amount.text)!,
            issueDate: _issueDate,
            dueDate: _dueDate,
            description: _description.text,
          );
      ref.read(ledgerVersionProvider.notifier).bump();
      if (!mounted) return;
      showMessage(context, '${_direction.label} kaydedildi.');
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kayıt ekle')),
    body: Narrow(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            SegmentedButton<Direction>(
              showSelectedIcon: false,
              segments: const <ButtonSegment<Direction>>[
                ButtonSegment<Direction>(value: Direction.receivable, label: Text('Alacak')),
                ButtonSegment<Direction>(value: Direction.payable, label: Text('Borç')),
              ],
              selected: <Direction>{_direction},
              onSelectionChanged: (Set<Direction> s) => setState(() => _direction = s.first),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 18),
              child: Text(
                _direction == Direction.receivable ? 'Cari bize ödeyecek.' : 'Biz cariye ödeyeceğiz.',
                style: TextStyle(color: Tones.of(context).muted),
              ),
            ),
            InkWell(
              key: const ValueKey<String>('cari-sec'),
              onTap: _pickContact,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Cari',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  suffixIcon: const Icon(Icons.chevron_right),
                  errorText: _contactMissing ? 'Kime ait olduğunu seçin.' : null,
                ),
                child: Text(_contact?.name ?? 'Seçin ya da yeni ekleyin', style: Theme.of(context).textTheme.bodyLarge),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<Unit>(
              key: const ValueKey<String>('birim'),
              initialValue: _unit,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Birim'),
              items: <DropdownMenuItem<Unit>>[for (final Unit u in Unit.values) DropdownMenuItem<Unit>(value: u, child: Text(u.label))],
              onChanged: (Unit? u) => _setUnit(u!),
            ),
            const SizedBox(height: 14),
            AmountField(controller: _amount, unit: _unit),
            const SizedBox(height: 14),
            DateField(
              label: 'Vade',
              value: _dueDate,
              first: _issueDate,
              emptyText: 'Belli değil',
              onChanged: (DateTime d) => setState(() => _dueDate = d),
              onClear: () => setState(() => _dueDate = null),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: <Widget>[
                for (final int n in const <int>[30, 60, 90, 120])
                  ChoiceChip(
                    label: Text('$n gün'),
                    selected: _dueDate == addDays(_issueDate, n),
                    onSelected: (_) => setState(() => _dueDate = addDays(_issueDate, n)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'Kayıt tarihi',
              value: _issueDate,
              onChanged: (DateTime d) => setState(() {
                _issueDate = d;
                if (_dueDate != null && _dueDate!.isBefore(d)) _dueDate = d;
              }),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _description,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)', hintText: 'Ör. fatura numarası', counterText: ''),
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
