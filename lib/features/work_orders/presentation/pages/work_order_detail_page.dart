import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/l10n/bidi.dart';
import '../../../../core/l10n/date_formatting.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../sync/presentation/widgets/pending_sync_icon.dart';
import '../../domain/entities/work_order.dart';
import '../../domain/entities/work_order_enums.dart';
import '../bloc/work_order_detail_cubit.dart';
import '../widgets/status_chip.dart';
import '../widgets/work_order_labels.dart';

class WorkOrderDetailPage extends StatelessWidget {
  const WorkOrderDetailPage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<WorkOrderDetailCubit>()..load(id),
      child: const _DetailView(),
    );
  }
}

class _DetailView extends StatelessWidget {
  const _DetailView();

  String _failureText(AppLocalizations l10n, Failure f) => switch (f) {
    ValidationFailure(code: ValidationCode.checklistIncomplete) =>
      l10n.completeNeedsChecklist,
    ValidationFailure(code: ValidationCode.workOrderClosed) =>
      l10n.workOrderClosed,
    ValidationFailure(code: ValidationCode.emptyNote) => l10n.noteEmpty,
    _ => l10n.genericError,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<WorkOrderDetailCubit, WorkOrderDetailState>(
      listenWhen: (a, b) => a.failureSeq != b.failureSeq,
      listener: (context, state) => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_failureText(l10n, state.actionFailure!))),
        ),
      builder: (context, state) {
        final detail = state.detail;
        return Scaffold(
          appBar: AppBar(
            title: Text(detail?.workOrder.number ?? ''),
            actions: [
              if (detail?.workOrder.hasPendingChanges ?? false)
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 16),
                  child: PendingSyncIcon(size: 22),
                ),
            ],
          ),
          body: switch (state.status) {
            WorkOrderDetailStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            WorkOrderDetailStatus.notFound => Center(
              child: Text(l10n.workOrderNotFound),
            ),
            WorkOrderDetailStatus.ready => _DetailBody(detail!),
          },
          bottomNavigationBar: detail == null
              ? null
              : _StatusActionBar(workOrder: detail.workOrder),
        );
      },
    );
  }
}

class _StatusActionBar extends StatelessWidget {
  const _StatusActionBar({required this.workOrder});

  final WorkOrder workOrder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final next = workOrder.status.next;
    if (next == null) return const SizedBox.shrink();

    final (label, icon) = switch (next) {
      WorkOrderStatus.enRoute => (l10n.actionStartTravel, Icons.directions_car),
      WorkOrderStatus.inProgress => (l10n.actionStartWork, Icons.build),
      _ => (l10n.actionComplete, Icons.check_circle),
    };
    final blocked =
        next == WorkOrderStatus.completed && !workOrder.isChecklistComplete;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (blocked)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 8),
                child: Text(
                  l10n.completeNeedsChecklist,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            FilledButton.icon(
              onPressed: blocked
                  ? null
                  : () => context.read<WorkOrderDetailCubit>().advanceStatus(),
              icon: Icon(icon),
              label: Text(label),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody(this.detail);

  final WorkOrderDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final w = detail.workOrder;
    final c = w.customer;
    final start = w.scheduledStart;
    final editable = !w.status.isClosed;

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
      children: [
        if (w.hasSyncIssue) ...[
          Card(
            margin: EdgeInsets.zero,
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              leading: Icon(
                Icons.sync_problem,
                color: theme.colorScheme.onErrorContainer,
              ),
              title: Text(
                l10n.workOrderHasIssue,
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
              trailing: Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onErrorContainer,
              ),
              onTap: () => context.push(Routes.syncIssues),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusChip(w.status),
            Text(
              w.priority.label(l10n),
              style: theme.textTheme.labelMedium?.copyWith(
                color: w.priority.color(theme.colorScheme),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(w.title.isolated, style: theme.textTheme.headlineSmall),
        if (start != null) ...[
          const SizedBox(height: 4),
          Text(
            context.formatSchedule(start, w.scheduledEnd),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        _Section(
          title: l10n.customerSection,
          child: Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.business_outlined),
                  title: Text(c.name.isolated),
                ),
                ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(c.address.isolated),
                ),
                if (c.phone != null)
                  ListTile(
                    leading: const Icon(Icons.phone_outlined),
                    title: Text(c.phone!.isolatedLtr),
                  ),
              ],
            ),
          ),
        ),
        if (w.description.isNotEmpty)
          _Section(
            title: l10n.descriptionSection,
            child: Text(
              w.description.isolated,
              style: theme.textTheme.bodyLarge,
            ),
          ),
        if (detail.checklist.isNotEmpty)
          _Section(
            title:
                '${l10n.checklistSection} · '
                '${l10n.checklistProgress(w.checklistDone, w.checklistTotal)}',
            child: Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final item in detail.checklist)
                    CheckboxListTile(
                      value: item.isDone,
                      onChanged: editable
                          ? (v) => context
                                .read<WorkOrderDetailCubit>()
                                .setChecklistItemDone(item.id, done: v!)
                          : null,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(item.label.isolated),
                      secondary: item.isPending
                          ? const PendingSyncIcon()
                          : null,
                    ),
                ],
              ),
            ),
          ),
        _Section(
          title: l10n.notesSection,
          child: _NotesSection(notes: detail.notes, canAdd: editable),
        ),
      ],
    );
  }
}

class _NotesSection extends StatefulWidget {
  const _NotesSection({required this.notes, required this.canAdd});

  final List<WorkOrderNote> notes;
  final bool canAdd;

  @override
  State<_NotesSection> createState() => _NotesSectionState();
}

class _NotesSectionState extends State<_NotesSection> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final saved = await context.read<WorkOrderDetailCubit>().addNote(
      _controller.text,
    );
    if (saved) _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.notes.isEmpty)
          Text(
            l10n.noNotes,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (final note in widget.notes)
          Card(
            margin: const EdgeInsetsDirectional.only(bottom: 8),
            child: ListTile(
              title: Text(note.body.isolated),
              subtitle: Text(
                '${note.isMine ? l10n.you : l10n.dispatcher} · '
                '${context.formatDay(note.createdAt)} '
                '${context.formatTime(note.createdAt)}',
              ),
              trailing: note.isPending ? const PendingSyncIcon() : null,
            ),
          ),
        if (widget.canAdd) ...[
          const SizedBox(height: 4),
          TextField(
            controller: _controller,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.newline,
            decoration: InputDecoration(
              hintText: l10n.addNoteHint,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: l10n.addNote,
                icon: const Icon(Icons.send),
                onPressed: _submit,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
