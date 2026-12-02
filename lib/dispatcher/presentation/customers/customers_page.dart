import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/l10n.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';
import '../failure_text.dart';
import '../shell/dispatch_top_bar.dart';
import 'customer_form_dialog.dart';
import 'customers_cubit.dart';

/// The office's customer list: search, add and edit.
class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CustomersCubit(getIt<DispatchRepository>())..load(),
      child: const Scaffold(
        appBar: DispatchTopBar(current: DispatchSection.customers),
        body: _CustomersView(),
      ),
    );
  }
}

class _CustomersView extends StatelessWidget {
  const _CustomersView();

  Future<void> _edit(BuildContext context, [Customer? customer]) async {
    final cubit = context.read<CustomersCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showCustomerForm(context, editing: customer);
    if (saved == null) return;
    cubit.saved(saved);
    if (context.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.customerSaved)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<CustomersCubit>().state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 320,
                child: TextField(
                  onChanged: context.read<CustomersCubit>().setQuery,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: l10n.customerSearchHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _edit(context),
                icon: const Icon(Icons.add),
                label: Text(l10n.newCustomer),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (state.status) {
            CustomersStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            CustomersStatus.failure => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(state.failure?.text(l10n) ?? l10n.genericError),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: context.read<CustomersCubit>().load,
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            ),
            CustomersStatus.ready => _CustomerTable(
              customers: state.visible,
              empty: state.customers.isEmpty
                  ? l10n.noCustomers
                  : l10n.noMatchingCustomers,
              onTap: (c) => _edit(context, c),
            ),
          },
        ),
      ],
    );
  }
}

class _CustomerTable extends StatelessWidget {
  const _CustomerTable({
    required this.customers,
    required this.empty,
    required this.onTap,
  });

  final List<Customer> customers;
  final String empty;
  final void Function(Customer) onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        Widget row(List<Widget> cells) => Row(
          children: [
            Expanded(flex: 3, child: cells[0]),
            Expanded(flex: 4, child: cells[1]),
            if (!compact) ...[
              Expanded(flex: 2, child: cells[2]),
              Expanded(flex: 3, child: cells[3]),
            ],
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
              child: DefaultTextStyle.merge(
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                child: row([
                  Text(l10n.fieldName),
                  Text(l10n.fieldAddress),
                  Text(l10n.fieldPhone),
                  Text(l10n.emailLabel),
                ]),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: customers.isEmpty
                  ? Center(child: Text(empty))
                  : ListView.separated(
                      itemCount: customers.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final c = customers[i];
                        return InkWell(
                          onTap: () => onTap(c),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: row([
                              Text(
                                c.name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(c.address, style: muted),
                              Text(c.phone ?? '–', style: muted),
                              Text(
                                c.email ?? '–',
                                style: muted,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ]),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
