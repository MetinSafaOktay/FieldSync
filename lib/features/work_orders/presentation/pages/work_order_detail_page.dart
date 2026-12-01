import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/bidi.dart';
import '../../../../core/l10n/date_formatting.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/entities/work_order.dart';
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<WorkOrderDetailCubit, WorkOrderDetailState>(
      builder: (context, state) {
        final detail = state.detail;
        return Scaffold(
          appBar: AppBar(title: Text(detail?.workOrder.number ?? '')),
          body: switch (state.status) {
            WorkOrderDetailStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            WorkOrderDetailStatus.notFound => Center(
              child: Text(l10n.workOrderNotFound),
            ),
            WorkOrderDetailStatus.ready => _DetailBody(detail!),
          },
        );
      },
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

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
      children: [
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
                      // Editing arrives with offline writes.
                      onChanged: null,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(item.label.isolated),
                    ),
                ],
              ),
            ),
          ),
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
