import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/date_formatting.dart';
import '../../../core/l10n/l10n.dart';
import '../../../features/work_orders/domain/entities/work_order_enums.dart';
import '../../../features/work_orders/presentation/widgets/status_chip.dart';
import '../../../features/work_orders/presentation/widgets/work_order_labels.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';
import '../../routes.dart';
import '../board/board_cubit.dart';
import '../failure_text.dart';
import '../form/work_order_form_dialog.dart';
import 'details_cubit.dart';

/// Everything about one work order, live: the row itself comes from the
/// board, its checklist, notes and photos from [DetailsCubit].
class DetailsPanel extends StatelessWidget {
  const DetailsPanel({super.key, required this.workOrderId});

  final String workOrderId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      key: ValueKey(workOrderId),
      create: (_) => DetailsCubit(getIt<DispatchRepository>(), workOrderId),
      child: BlocListener<DetailsCubit, DetailsState>(
        listenWhen: (a, b) =>
            b.actionFailure != null && a.actionFailure != b.actionFailure,
        listener: (context, state) =>
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.actionFailure!.text(context.l10n))),
            ),
        child: const _DetailsView(),
      ),
    );
  }
}

class _DetailsView extends StatelessWidget {
  const _DetailsView();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final id = context.read<DetailsCubit>().workOrderId;
    final board = context.watch<BoardCubit>().state;
    final order = board.byId(id);

    if (order == null) {
      return _Frame(
        child: Center(
          child: board.status == BoardStatus.loading
              ? const CircularProgressIndicator()
              : Text(l10n.workOrderNotFound),
        ),
      );
    }

    final details = context.watch<DetailsCubit>().state;
    final theme = Theme.of(context);
    final technician = board.technician(order.assigneeId);

    return _Frame(
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 32),
        children: [
          Row(
            children: [
              Text(order.number, style: theme.textTheme.labelLarge),
              const SizedBox(width: 12),
              StatusChip(order.status),
            ],
          ),
          const SizedBox(height: 8),
          Text(order.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                Icons.circle,
                size: 10,
                color: order.priority.color(theme.colorScheme),
              ),
              const SizedBox(width: 6),
              Text(
                order.priority.label(l10n),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Actions(order: order, busy: details.busy),
          _Section(
            title: l10n.customerSection,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(order.customerName),
                Text(
                  order.customerAddress,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          _Section(
            title: l10n.technicianSection,
            child: Text(technician?.fullName ?? l10n.unassigned),
          ),
          _Section(
            title: l10n.scheduleSection,
            child: Text(
              order.scheduledStart == null
                  ? l10n.notScheduled
                  : context.formatSchedule(
                      order.scheduledStart!,
                      order.scheduledEnd,
                    ),
            ),
          ),
          _Section(
            title: l10n.progressSection,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (order.startedAt != null)
                  Text(l10n.startedAt(_moment(context, order.startedAt!))),
                if (order.completedAt != null)
                  Text(l10n.completedAt(_moment(context, order.completedAt!))),
                Text(
                  l10n.updatedAt(_moment(context, order.updatedAt)),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (order.description.isNotEmpty)
            _Section(
              title: l10n.descriptionSection,
              child: Text(order.description),
            ),
          if (details.details == null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 24),
              child: Center(
                child: details.loadFailure != null
                    ? Text(details.loadFailure!.text(l10n))
                    : const CircularProgressIndicator(),
              ),
            )
          else ...[
            _Section(
              title: l10n.checklistSection,
              child: _Checklist(
                items: details.details!.checklist,
                editable: !order.status.isClosed,
                busy: details.busy,
              ),
            ),
            _Section(
              title: l10n.notesSection,
              child: _Notes(notes: details.details!.notes),
            ),
            _Section(
              title: l10n.attachmentsSection,
              child: _Attachments(items: details.details!.attachments),
            ),
          ],
        ],
      ),
    );
  }

  static String _moment(BuildContext context, DateTime t) =>
      '${context.formatDay(t)} ${context.formatTime(t)}';
}

/// Panel chrome with a close button.
class _Frame extends StatelessWidget {
  const _Frame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(4),
            child: IconButton(
              tooltip: context.l10n.close,
              icon: const Icon(Icons.close),
              onPressed: () => context.go(DispatchRoutes.board),
            ),
          ),
        ),
        Expanded(child: child),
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
      padding: const EdgeInsetsDirectional.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.order, required this.busy});

  final BoardWorkOrder order;
  final bool busy;

  Future<void> _confirmCancel(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<DetailsCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cancelWorkOrder),
        content: Text(l10n.cancelWorkOrderConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.back),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.cancelWorkOrder),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.cancelWorkOrder(order.version);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final closed = order.status.isClosed;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!closed)
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => showWorkOrderForm(context, editing: order),
            icon: const Icon(Icons.edit_outlined),
            label: Text(l10n.editWorkOrder),
          ),
        if (!closed)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: busy ? null : () => _confirmCancel(context),
            icon: const Icon(Icons.cancel_outlined),
            label: Text(l10n.cancelWorkOrder),
          ),
        if (order.status == WorkOrderStatus.cancelled)
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => context.read<DetailsCubit>().reopen(order.version),
            icon: const Icon(Icons.restart_alt),
            label: Text(l10n.reopenWorkOrder),
          ),
      ],
    );
  }
}

class _Checklist extends StatefulWidget {
  const _Checklist({
    required this.items,
    required this.editable,
    required this.busy,
  });

  final List<DetailChecklistItem> items;
  final bool editable;
  final bool busy;

  @override
  State<_Checklist> createState() => _ChecklistState();
}

class _ChecklistState extends State<_Checklist> {
  final _newItem = TextEditingController();

  @override
  void dispose() {
    _newItem.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final added = await context.read<DetailsCubit>().addChecklistItem(
      _newItem.text,
    );
    if (added) _newItem.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.items.isEmpty)
          Text(l10n.noChecklist)
        else
          for (final item in widget.items)
            Row(
              children: [
                Icon(
                  item.isDone
                      ? Icons.check_box_outlined
                      : Icons.check_box_outline_blank,
                  size: 20,
                  color: item.isDone ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.label,
                    style: item.isDone
                        ? TextStyle(color: scheme.onSurfaceVariant)
                        : null,
                  ),
                ),
                if (widget.editable)
                  IconButton(
                    tooltip: l10n.removeChecklistItem,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: widget.busy
                        ? null
                        : () => context
                              .read<DetailsCubit>()
                              .removeChecklistItem(item.id),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
        if (widget.editable) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newItem,
                  enabled: !widget.busy,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.newChecklistItemHint,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: l10n.addChecklistItem,
                onPressed: widget.busy ? null : _add,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes({required this.notes});

  final List<DetailNote> notes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (notes.isEmpty) return Text(l10n.noNotes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final n in notes)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${n.authorName} · ${context.formatDay(n.createdAt)} '
                  '${context.formatTime(n.createdAt)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(n.body),
              ],
            ),
          ),
      ],
    );
  }
}

class _Attachments extends StatelessWidget {
  const _Attachments({required this.items});

  final List<DetailAttachment> items;

  void _open(BuildContext context, DetailAttachment a) => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: Stack(
        children: [
          InteractiveViewer(child: Image.network(a.url!)),
          PositionedDirectional(
            top: 4,
            end: 4,
            child: IconButton.filledTonal(
              tooltip: context.l10n.close,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    if (items.isEmpty) return Text(l10n.noAttachments);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final a in items)
          Tooltip(
            message: a.kind == AttachmentKind.signature
                ? l10n.customerSignature
                : '${context.formatDay(a.capturedAt)} '
                      '${context.formatTime(a.capturedAt)}',
            child: InkWell(
              onTap: a.url == null ? null : () => _open(context, a),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 104,
                height: 104,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: a.kind == AttachmentKind.signature
                      ? Colors.white
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: a.url == null
                    ? const Icon(Icons.broken_image_outlined)
                    : Image.network(
                        a.url!,
                        fit: a.kind == AttachmentKind.signature
                            ? BoxFit.contain
                            : BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}
