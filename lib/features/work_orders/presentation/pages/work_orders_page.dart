import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../sync/presentation/cubit/sync_cubit.dart';
import '../../../sync/presentation/widgets/sync_indicator.dart';
import '../bloc/work_orders_bloc.dart';
import '../widgets/work_order_tile.dart';

class WorkOrdersPage extends StatelessWidget {
  const WorkOrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<WorkOrdersBloc>()..add(const WorkOrdersStarted()),
      child: const _WorkOrdersView(),
    );
  }
}

class _WorkOrdersView extends StatelessWidget {
  const _WorkOrdersView();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.workOrdersTitle),
        actions: [
          const SyncIndicator(),
          IconButton(
            tooltip: l10n.settingsTitle,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(112),
          child: _FilterBar(),
        ),
      ),
      body: BlocBuilder<WorkOrdersBloc, WorkOrdersState>(
        builder: (context, state) {
          if (state.status == WorkOrdersStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == WorkOrdersStatus.failure) {
            return _Message(icon: Icons.error_outline, text: l10n.genericError);
          }
          final items = state.visible;
          return RefreshIndicator(
            onRefresh: () => context.read<SyncCubit>().syncNow(),
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      _Message(
                        icon: Icons.assignment_outlined,
                        text: state.all.isEmpty
                            ? l10n.workOrdersEmpty
                            : l10n.noMatchingWorkOrders,
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsetsDirectional.only(
                      top: 8,
                      bottom: 24,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, i) => WorkOrderTile(
                      workOrder: items[i],
                      onTap: () => context.push(Routes.workOrder(items[i].id)),
                    ),
                  ),
          );
        },
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filter = context.select((WorkOrdersBloc b) => b.state.filter);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
      child: Column(
        children: [
          SearchBar(
            hintText: l10n.searchHint,
            leading: const Icon(Icons.search),
            elevation: const WidgetStatePropertyAll(0),
            onChanged: (q) =>
                context.read<WorkOrdersBloc>().add(WorkOrdersQueryChanged(q)),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<WorkOrderFilter>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: WorkOrderFilter.today,
                  label: Text(l10n.filterToday),
                ),
                ButtonSegment(
                  value: WorkOrderFilter.open,
                  label: Text(l10n.filterOpen),
                ),
                ButtonSegment(
                  value: WorkOrderFilter.done,
                  label: Text(l10n.filterDone),
                ),
              ],
              selected: {filter},
              onSelectionChanged: (s) => context.read<WorkOrdersBloc>().add(
                WorkOrdersFilterChanged(s.first),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 32,
        vertical: 64,
      ),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
