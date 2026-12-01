import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/date_formatting.dart';
import '../../../core/l10n/l10n.dart';
import '../../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../../features/settings/presentation/cubit/locale_cubit.dart';
import '../../../features/work_orders/presentation/widgets/status_chip.dart';
import '../../../features/work_orders/presentation/widgets/work_order_labels.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../routes.dart';
import '../details/details_panel.dart';
import '../failure_text.dart';
import '../form/work_order_form_dialog.dart';
import 'board_cubit.dart';

/// The office's live board: every work order, filterable by status and
/// technician, with the selected one's details beside it.
class BoardPage extends StatelessWidget {
  const BoardPage({super.key, this.selectedId});

  final String? selectedId;

  static const _sidebarBreakpoint = 1100.0;
  static const _panelBreakpoint = 900.0;

  @override
  Widget build(BuildContext context) {
    return BlocListener<BoardCubit, BoardState>(
      listenWhen: (a, b) =>
          b.failure != null && a.failure != b.failure && b.orders.isNotEmpty,
      listener: (context, state) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.failure!.text(context.l10n))),
      ),
      child: Scaffold(
        appBar: const _TopBar(),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final selected = selectedId;
            if (selected != null && width < _panelBreakpoint) {
              return DetailsPanel(workOrderId: selected);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (width >= _sidebarBreakpoint) ...[
                  const SizedBox(width: 260, child: _Sidebar()),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: _BoardTable(
                    selectedId: selected,
                    showAssigneeFilter: width < _sidebarBreakpoint,
                  ),
                ),
                if (selected != null) ...[
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: width >= _sidebarBreakpoint ? 460 : 400,
                    child: DetailsPanel(workOrderId: selected),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Top bar
// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget implements PreferredSizeWidget {
  const _TopBar();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = context.select((AuthCubit c) => c.state.user?.email ?? '');
    return AppBar(
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          Icon(
            Icons.sync_alt_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Text(l10n.dispatchTitle),
          const SizedBox(width: 16),
          const _LiveBadge(),
        ],
      ),
      actions: [
        PopupMenuButton<String>(
          tooltip: l10n.languageMenu,
          icon: const Icon(Icons.translate),
          onSelected: (code) => context.read<LocaleCubit>().setLocale(
            code == 'system' ? null : Locale(code),
          ),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'system', child: Text(l10n.languageSystem)),
            PopupMenuItem(value: 'en', child: Text(l10n.languageEnglish)),
            PopupMenuItem(value: 'tr', child: Text(l10n.languageTurkish)),
            PopupMenuItem(value: 'ar', child: Text(l10n.languageArabic)),
          ],
        ),
        if (MediaQuery.sizeOf(context).width > 700)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
            child: Center(
              child: Text(email, style: Theme.of(context).textTheme.bodySmall),
            ),
          ),
        IconButton(
          tooltip: l10n.signOut,
          icon: const Icon(Icons.logout),
          onPressed: () => context.read<AuthCubit>().signOut(),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    final live = context.select((BoardCubit c) => c.state.live);
    final scheme = Theme.of(context).colorScheme;
    final color = live ? Colors.green.shade600 : scheme.outline;
    return Tooltip(
      message: live
          ? context.l10n.liveConnected
          : context.l10n.liveReconnecting,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            live ? context.l10n.liveConnected : context.l10n.liveReconnecting,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sidebar: technicians with their open work orders
// ---------------------------------------------------------------------------

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BoardCubit>().state;
    final cubit = context.read<BoardCubit>();

    Widget entry(AssigneeFilter filter, Widget leading, String label) =>
        ListTile(
          dense: true,
          selected: state.assignee == filter,
          leading: leading,
          title: Text(label, overflow: TextOverflow.ellipsis),
          trailing: Text(
            '${state.openCountFor(filter)}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          shape: const StadiumBorder(),
          onTap: () => cubit.setAssignee(filter),
        );

    return ListView(
      padding: const EdgeInsetsDirectional.all(8),
      children: [
        entry(
          const AnyAssignee(),
          const Icon(Icons.inbox_outlined),
          l10n.allWorkOrders,
        ),
        entry(
          const Unassigned(),
          const Icon(Icons.person_off_outlined),
          l10n.unassigned,
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
          child: Text(
            l10n.techniciansSection,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final t in state.technicians)
          entry(AssignedTo(t.id), _Avatar(name: t.fullName), t.fullName),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.radius = 14});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p.characters.first)
        .join();
    return CircleAvatar(
      radius: radius,
      child: Text(initials, style: TextStyle(fontSize: radius * 0.8)),
    );
  }
}

// ---------------------------------------------------------------------------
// Toolbar and table
// ---------------------------------------------------------------------------

class _BoardTable extends StatelessWidget {
  const _BoardTable({
    required this.selectedId,
    required this.showAssigneeFilter,
  });

  final String? selectedId;
  final bool showAssigneeFilter;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BoardCubit>().state;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(showAssigneeFilter: showAssigneeFilter),
        const Divider(height: 1),
        Expanded(
          child: switch (state.status) {
            BoardStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            BoardStatus.failure => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(state.failure?.text(l10n) ?? l10n.genericError),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: context.read<BoardCubit>().retry,
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            ),
            BoardStatus.ready => _Rows(state: state, selectedId: selectedId),
          },
        ),
      ],
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.showAssigneeFilter});

  final bool showAssigneeFilter;

  String _viewLabel(BuildContext context, BoardView v) {
    final l10n = context.l10n;
    return switch (v) {
      BoardView.open => l10n.viewOpen,
      BoardView.inField => l10n.viewInField,
      BoardView.completed => l10n.statusCompleted,
      BoardView.cancelled => l10n.statusCancelled,
      BoardView.all => l10n.viewAll,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<BoardCubit>();
    final state = context.watch<BoardCubit>().state;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<BoardView>(
            showSelectedIcon: false,
            segments: [
              for (final v in BoardView.values)
                ButtonSegment(
                  value: v,
                  label: Text('${_viewLabel(context, v)} ${state.countFor(v)}'),
                ),
            ],
            selected: {state.view},
            onSelectionChanged: (s) => cubit.setView(s.single),
          ),
          if (showAssigneeFilter)
            DropdownButton<AssigneeFilter>(
              value: state.assignee,
              onChanged: (f) => cubit.setAssignee(f!),
              items: [
                DropdownMenuItem(
                  value: const AnyAssignee(),
                  child: Text(l10n.allWorkOrders),
                ),
                DropdownMenuItem(
                  value: const Unassigned(),
                  child: Text(l10n.unassigned),
                ),
                for (final t in state.technicians)
                  DropdownMenuItem(
                    value: AssignedTo(t.id),
                    child: Text(t.fullName),
                  ),
              ],
            ),
          SizedBox(
            width: 280,
            child: TextField(
              onChanged: cubit.setQuery,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.searchHint,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          FilledButton.icon(
            onPressed: () => showWorkOrderForm(context),
            icon: const Icon(Icons.add),
            label: Text(l10n.newWorkOrder),
          ),
        ],
      ),
    );
  }
}

/// Column widths shared by the header and the rows.
abstract final class _Cols {
  static const number = 96.0;
  static const status = 140.0;
  static const priority = 120.0;
  static const schedule = 190.0;
  static const checklist = 110.0;
}

class _Rows extends StatelessWidget {
  const _Rows({required this.state, required this.selectedId});

  final BoardState state;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rows = state.visible;
    final header = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 860;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
              child: DefaultTextStyle.merge(
                style: header,
                child: Row(
                  children: [
                    SizedBox(width: _Cols.number, child: Text(l10n.colNumber)),
                    Expanded(flex: 3, child: Text(l10n.colWorkOrder)),
                    SizedBox(width: _Cols.status, child: Text(l10n.colStatus)),
                    if (!compact)
                      SizedBox(
                        width: _Cols.priority,
                        child: Text(l10n.colPriority),
                      ),
                    Expanded(flex: 2, child: Text(l10n.colTechnician)),
                    if (!compact)
                      SizedBox(
                        width: _Cols.schedule,
                        child: Text(l10n.colSchedule),
                      ),
                    SizedBox(
                      width: _Cols.checklist,
                      child: Text(l10n.colChecklist),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: rows.isEmpty
                  ? Center(child: Text(l10n.noMatchingWorkOrders))
                  : ListView.separated(
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) => _Row(
                        order: rows[i],
                        technician: state.technician(rows[i].assigneeId),
                        selected: rows[i].id == selectedId,
                        flashing: state.flashing.contains(rows[i].id),
                        compact: compact,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.order,
    required this.technician,
    required this.selected,
    required this.flashing,
    required this.compact,
  });

  final BoardWorkOrder order;
  final Technician? technician;
  final bool selected;
  final bool flashing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final w = order;
    final background = flashing
        ? scheme.tertiaryContainer
        : selected
        ? scheme.secondaryContainer
        : Colors.transparent;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => context.go(DispatchRoutes.workOrder(w.id)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOut,
          color: background,
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 16,
            vertical: 10,
          ),
          child: Row(
            children: [
              SizedBox(
                width: _Cols.number,
                child: Text(
                  w.number,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      w.customerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: _Cols.status,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: StatusChip(w.status),
                ),
              ),
              if (!compact)
                SizedBox(
                  width: _Cols.priority,
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 10,
                        color: w.priority.color(scheme),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          w.priority.label(l10n),
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                flex: 2,
                child: technician == null
                    ? Text(
                        l10n.unassigned,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                    : Row(
                        children: [
                          _Avatar(name: technician!.fullName, radius: 12),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              technician!.fullName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
              ),
              if (!compact)
                SizedBox(
                  width: _Cols.schedule,
                  child: Text(
                    w.scheduledStart == null
                        ? l10n.notScheduled
                        : context.formatSchedule(
                            w.scheduledStart!,
                            w.scheduledEnd,
                          ),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              SizedBox(
                width: _Cols.checklist,
                child: w.checklistTotal == 0
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${w.checklistDone}/${w.checklistTotal}',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 80,
                            child: LinearProgressIndicator(
                              value: w.checklistDone / w.checklistTotal,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
