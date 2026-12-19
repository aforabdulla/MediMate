import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// 2.1 Add or edit a medicine: dose, instructions, dates, timings, stock (2.7).
class MedicineFormScreen extends StatefulWidget {
  const MedicineFormScreen({super.key, this.medicine});
  final Medicine? medicine;

  @override
  State<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends State<MedicineFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Medicine? m = widget.medicine;
  late final _name = TextEditingController(text: m?.name);
  late final _dose = TextEditingController(text: m?.dose ?? '');
  late final _instructions = TextEditingController(text: m?.instructions);
  late final _stock = TextEditingController(text: m?.stockCount?.toString());
  late final _lowDays = TextEditingController(text: '${m?.lowStockDays ?? 7}');
  late String _form_ = m?.form ?? 'Tablet';
  late DateTime _start = m?.startDate ?? dateOnly(DateTime.now());
  late DateTime? _end = m?.endDate;
  late List<TimeOfDay> _times = m?.sortedTimes ?? [const TimeOfDay(hour: 8, minute: 0)];
  late bool _stockAlert = m?.stockAlert ?? false;
  late bool _active = m?.isActive ?? true;
  bool _busy = false;

  static const _presets = [
    TimeOfDay(hour: 8, minute: 0),
    TimeOfDay(hour: 12, minute: 0),
    TimeOfDay(hour: 18, minute: 0),
    TimeOfDay(hour: 22, minute: 0),
  ];

  @override
  void dispose() {
    for (final c in [_name, _dose, _instructions, _stock, _lowDays]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _hasTime(TimeOfDay t) => _times.any((x) => minutesOf(x) == minutesOf(t));

  void _toggleTime(TimeOfDay t) => setState(() {
        if (_hasTime(t)) {
          _times = _times.where((x) => minutesOf(x) != minutesOf(t)).toList();
        } else {
          _times = [..._times, t]..sort((a, b) => minutesOf(a).compareTo(minutesOf(b)));
        }
      });

  Future<void> _addCustomTime() async {
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (t != null && !_hasTime(t)) _toggleTime(t);
  }

  Future<void> _pickDate({required bool start}) async {
    final first = DateTime(2020);
    final picked = await showDatePicker(
      context: context,
      firstDate: start ? first : _start,
      lastDate: DateTime(2100),
      initialDate: start ? _start : (_end ?? _start.add(const Duration(days: 30))),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end != null && _end!.isBefore(_start)) _end = _start;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_times.isEmpty) {
      showMessage(context, 'Choose at least one time.', error: true);
      return;
    }
    final app = context.read<AppState>();
    final stock = int.tryParse(_stock.text.trim());
    final med = Medicine(
      id: m?.id ?? '',
      groupId: app.group!.id,
      name: _name.text,
      dose: _dose.text,
      form: _form_,
      instructions: _instructions.text,
      startDate: _start,
      endDate: _end,
      times: _times,
      stockCount: stock,
      stockAlert: _stockAlert && stock != null,
      lowStockDays: int.tryParse(_lowDays.text) ?? 7,
      isActive: _active,
      createdAt: m?.createdAt ?? DateTime.now(),
    );
    setState(() => _busy = true);
    final ok = await runGuarded(context, () => app.saveMedicine(med, isNew: m == null),
        success: m == null ? 'Medicine added' : 'Medicine updated');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final app = context.read<AppState>();
    if (!await confirm(context, 'Delete ${m!.name}?', 'Its dose history will be deleted too.',
        ok: 'Delete', danger: true)) {
      return;
    }
    if (!mounted) return;
    final ok = await runGuarded(context, () => app.deleteMedicine(m!), success: 'Medicine deleted');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MMM d, yyyy');
    final customTimes = _times.where((t) => !_presets.any((p) => minutesOf(p) == minutesOf(t)));

    return Scaffold(
      appBar: AppBar(
        title: Text(m == null ? 'Add Medicine' : 'Edit Medicine'),
        actions: [
          if (m != null) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Medication Name',
                hintText: 'e.g. Metformin',
                prefixIcon: Icon(Icons.medication_rounded, color: AppColors.primary),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the medicine name' : null,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _dose,
                    decoration: const InputDecoration(labelText: 'Dose', hintText: '500mg'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the dose' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _form_,
                    decoration: const InputDecoration(labelText: 'Form'),
                    items: [for (final f in medicineForms) DropdownMenuItem(value: f, child: Text(f))],
                    onChanged: (v) => setState(() => _form_ = v ?? 'Tablet'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _instructions,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Instructions (optional)', hintText: 'e.g. After breakfast'),
            ),
            const SectionTitle('Timing'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _presets)
                  FilterChip(
                    label: Text(formatTime(t)),
                    selected: _hasTime(t),
                    onSelected: (_) => _toggleTime(t),
                    selectedColor: AppColors.primary,
                    checkmarkColor: Colors.white,
                    labelStyle: TextStyle(color: _hasTime(t) ? Colors.white : AppColors.ink),
                  ),
                for (final t in customTimes)
                  InputChip(
                    label: Text(formatTime(t)),
                    selected: true,
                    selectedColor: AppColors.primary,
                    showCheckmark: false,
                    labelStyle: const TextStyle(color: Colors.white),
                    deleteIconColor: Colors.white,
                    onDeleted: () => _toggleTime(t),
                  ),
                ActionChip(avatar: const Icon(Icons.add_rounded, size: 18), label: const Text('Other time'), onPressed: _addCustomTime),
              ],
            ),
            const SectionTitle('Dates'),
            Row(
              children: [
                Expanded(
                  child: _DateField(label: 'Start Date', value: fmt.format(_start), onTap: () => _pickDate(start: true)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _DateField(
                    label: 'End Date',
                    value: _end == null ? 'Ongoing' : fmt.format(_end!),
                    onTap: () => _pickDate(start: false),
                    onClear: _end == null ? null : () => setState(() => _end = null),
                  ),
                ),
              ],
            ),
            const SectionTitle('Stock'),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _stock,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Units in stock', hintText: 'e.g. 30'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _lowDays,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Warn when (days left)'),
                    validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'At least 1' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.notifications_rounded),
                title: const Text('Stock Alert'),
                subtitle: Text('Notify when low (e.g. ${_lowDays.text.isEmpty ? 7 : _lowDays.text} days)'),
                value: _stockAlert && _stock.text.trim().isNotEmpty,
                onChanged: _stock.text.trim().isEmpty ? null : (v) => setState(() => _stockAlert = v),
              ),
            ),
            if (m != null) ...[
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.pause_circle_outline_rounded),
                  title: const Text('Active'),
                  subtitle: const Text('Turn off to pause this medicine'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ),
            ],
            const SizedBox(height: 28),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.value, required this.onTap, this.onClear});
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
          suffixIcon: onClear == null ? null : IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: onClear),
        ),
        child: Text(value),
      ),
    );
  }
}
