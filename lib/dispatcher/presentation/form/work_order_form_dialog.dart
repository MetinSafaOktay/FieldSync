import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../../../core/error/failures.dart';
import '../../../core/l10n/date_formatting.dart';
import '../../../core/l10n/l10n.dart';
import '../../../features/work_orders/domain/entities/work_order_enums.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';
import '../customers/customer_form_dialog.dart';
import '../failure_text.dart';
import 'work_order_form_cubit.dart';

/// Creates a work order, or edits [editing]. Resolves to true once saved.
Future<bool> showWorkOrderForm(
  BuildContext context, {
  BoardWorkOrder? editing,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => BlocProvider(
      create: (_) =>
          WorkOrderFormCubit(getIt<DispatchRepository>(), editing: editing)
            ..load(),
      child: const _WorkOrderFormDialog(),
    ),
  );
  return saved ?? false;
}

class _WorkOrderFormDialog extends StatefulWidget {
  const _WorkOrderFormDialog();

  @override
  State<_WorkOrderFormDialog> createState() => _WorkOrderFormDialogState();
}

class _WorkOrderFormDialogState extends State<_WorkOrderFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final BoardWorkOrder? _editing = context
      .read<WorkOrderFormCubit>()
      .editing;
  late final WorkOrderDraft _initial = _editing == null
      ? const WorkOrderDraft(customerId: '', title: '')
      : WorkOrderDraft.fromWorkOrder(_editing);

  late final _title = TextEditingController(text: _initial.title);
  late final _description = TextEditingController(text: _initial.description);
  final _checklist = TextEditingController();
  late String? _customerId = _initial.customerId.isEmpty
      ? null
      : _initial.customerId;
  late String? _assigneeId = _initial.assigneeId;
  late WorkOrderPriority _priority = _initial.priority;
  late DateTime? _day = _initial.scheduledStart?.toLocal();
  late TimeOfDay? _start = _time(_initial.scheduledStart);
  late TimeOfDay? _end = _time(_initial.scheduledEnd);
  String? _scheduleError;

  static TimeOfDay? _time(DateTime? t) =>
      t == null ? null : TimeOfDay.fromDateTime(t.toLocal());

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _checklist.dispose();
    super.dispose();
  }

  DateTime? _at(TimeOfDay? t) => _day == null || t == null
      ? null
      : DateTime(_day!.year, _day!.month, _day!.day, t.hour, t.minute);

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null) return;
    setState(() {
      _day = picked;
      _start ??= const TimeOfDay(hour: 9, minute: 0);
      _end ??= const TimeOfDay(hour: 11, minute: 0);
    });
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          (start ? _start : _end) ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    setState(() => start ? _start = picked : _end = picked);
  }

  Future<void> _addCustomer() async {
    final cubit = context.read<WorkOrderFormCubit>();
    final customer = await showCustomerForm(context);
    if (customer == null) return;
    cubit.customerAdded(customer);
    setState(() => _customerId = customer.id);
  }

  void _submit() {
    final l10n = context.l10n;
    final start = _at(_start);
    final end = _at(_end);
    setState(() {
      _scheduleError = start != null && end != null && !end.isAfter(start)
          ? l10n.endBeforeStart
          : null;
    });
    if (!_formKey.currentState!.validate() || _scheduleError != null) return;
    context.read<WorkOrderFormCubit>().submit(
      WorkOrderDraft(
        customerId: _customerId!,
        title: _title.text.trim(),
        description: _description.text.trim(),
        priority: _priority,
        assigneeId: _assigneeId,
        scheduledStart: start,
        scheduledEnd: end,
        checklist: _checklist.text
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<WorkOrderFormCubit, WorkOrderFormState>(
      listener: (context, state) {
        if (state.status == FormStatus.saved) Navigator.pop(context, true);
        // The dialog was opened on an old version; close it so the office
        // sees the current one before editing again.
        if (state.failure is StaleWriteFailure) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.staleWrite)));
          Navigator.pop(context, false);
        }
      },
      builder: (context, state) {
        final busy = state.status == FormStatus.submitting;
        return AlertDialog(
          title: Text(
            _editing == null ? l10n.newWorkOrder : l10n.editWorkOrder,
          ),
          content: SizedBox(
            width: 560,
            child: switch (state.status) {
              FormStatus.loading => const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              ),
              FormStatus.failure when state.customers.isEmpty => SizedBox(
                height: 160,
                child: Center(
                  child: Text(state.failure?.text(l10n) ?? l10n.genericError),
                ),
              ),
              _ => _fields(context, state, busy),
            },
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: busy || state.status != FormStatus.ready
                  ? null
                  : _submit,
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_editing == null ? l10n.create : l10n.save),
            ),
          ],
        );
      },
    );
  }

  Widget _fields(BuildContext context, WorkOrderFormState state, bool busy) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    const gap = SizedBox(height: 16);
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    // Rebuilt when a customer is added from here, so the
                    // new one shows up selected.
                    key: ValueKey(_customerId),
                    initialValue: _customerId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.fieldCustomer),
                    items: [
                      for (final c in state.customers)
                        DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            '${c.name} · ${c.address}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setState(() => _customerId = v),
                    validator: (v) => v == null ? l10n.customerRequired : null,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 8),
                  child: IconButton.filledTonal(
                    tooltip: l10n.newCustomer,
                    onPressed: busy ? null : _addCustomer,
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                  ),
                ),
              ],
            ),
            gap,
            TextFormField(
              controller: _title,
              enabled: !busy,
              decoration: InputDecoration(labelText: l10n.fieldTitle),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? l10n.titleRequired : null,
            ),
            gap,
            TextFormField(
              controller: _description,
              enabled: !busy,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: l10n.fieldDescription),
            ),
            gap,
            Text(l10n.fieldPriority, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<WorkOrderPriority>(
              segments: [
                for (final p in WorkOrderPriority.values)
                  ButtonSegment(value: p, label: Text(_shortPriority(l10n, p))),
              ],
              selected: {_priority},
              showSelectedIcon: false,
              onSelectionChanged: busy
                  ? null
                  : (s) => setState(() => _priority = s.single),
            ),
            gap,
            DropdownButtonFormField<String?>(
              initialValue: _assigneeId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.fieldTechnician),
              items: [
                DropdownMenuItem(child: Text(l10n.unassigned)),
                // Inactive technicians can't get new work; the current
                // assignee stays selectable so editing keeps it.
                for (final t in state.technicians.where(
                  (t) => t.active || t.id == _initial.assigneeId,
                ))
                  DropdownMenuItem(value: t.id, child: Text(t.fullName)),
              ],
              onChanged: busy ? null : (v) => setState(() => _assigneeId = v),
            ),
            gap,
            Text(l10n.scheduleSection, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : _pickDay,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    _day == null ? l10n.fieldDate : context.formatDay(_day!),
                  ),
                ),
                if (_day != null) ...[
                  OutlinedButton(
                    onPressed: busy ? null : () => _pickTime(true),
                    child: Text(
                      '${l10n.fieldStart} ${_start?.format(context) ?? ''}',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : () => _pickTime(false),
                    child: Text(
                      '${l10n.fieldEnd} ${_end?.format(context) ?? ''}',
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.clearSchedule,
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            _day = null;
                            _start = null;
                            _end = null;
                            _scheduleError = null;
                          }),
                    icon: const Icon(Icons.event_busy_outlined),
                  ),
                ],
              ],
            ),
            if (_scheduleError != null) ...[
              const SizedBox(height: 4),
              Text(
                _scheduleError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            if (_editing == null) ...[
              gap,
              TextFormField(
                controller: _checklist,
                enabled: !busy,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(
                  labelText: l10n.fieldChecklist,
                  helperText: l10n.checklistLinesHint,
                  alignLabelWithHint: true,
                ),
              ),
            ],
            if (state.failure != null &&
                state.failure is! StaleWriteFailure) ...[
              gap,
              Text(
                state.failure!.text(l10n),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The segmented control has little room: "High" instead of
  /// "High priority".
  static String _shortPriority(AppLocalizations l10n, WorkOrderPriority p) =>
      switch (p) {
        WorkOrderPriority.low => l10n.priorityShortLow,
        WorkOrderPriority.normal => l10n.priorityShortNormal,
        WorkOrderPriority.high => l10n.priorityShortHigh,
        WorkOrderPriority.urgent => l10n.priorityUrgent,
      };
}
