import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/l10n.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';
import '../board/board_cubit.dart';
import '../failure_text.dart';
import '../shell/dispatch_top_bar.dart';
import 'technician_dialogs.dart';
import 'technicians_cubit.dart';

/// Technician accounts: add new hires, edit, deactivate, reset passwords.
class TechniciansPage extends StatelessWidget {
  const TechniciansPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => TechniciansCubit(getIt<DispatchRepository>())..load(),
      child: const Scaffold(
        appBar: DispatchTopBar(current: DispatchSection.technicians),
        body: _TechniciansView(),
      ),
    );
  }
}

enum _Action { edit, resetPassword, deactivate, activate }

class _TechniciansView extends StatelessWidget {
  const _TechniciansView();

  /// Assignment lists on the board follow account changes.
  void _refreshBoard(BuildContext context) =>
      context.read<BoardCubit>().loadTechnicians();

  void _saved(BuildContext context) {
    _refreshBoard(context);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.technicianSaved)));
  }

  Future<void> _onAction(
    BuildContext context,
    TechnicianAccount account,
    _Action action,
  ) async {
    final cubit = context.read<TechniciansCubit>();
    switch (action) {
      case _Action.edit:
        if (await showTechnicianForm(context, editing: account) &&
            context.mounted) {
          _saved(context);
        }
      case _Action.resetPassword:
        await showResetPassword(context, account);
      case _Action.activate:
        if (await cubit.setActive(account, active: true) && context.mounted) {
          _saved(context);
        }
      case _Action.deactivate:
        if (await _confirmDeactivate(context, account) &&
            await cubit.setActive(account, active: false) &&
            context.mounted) {
          _saved(context);
        }
    }
  }

  Future<bool> _confirmDeactivate(
    BuildContext context,
    TechnicianAccount account,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${l10n.deactivate} · ${account.fullName}'),
        content: Text(l10n.deactivateConfirm(account.fullName)),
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
            child: Text(l10n.deactivate),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<TechniciansCubit>().state;
    return BlocListener<TechniciansCubit, TechniciansState>(
      // Failures inside dialogs are shown there; these come from the list.
      listenWhen: (a, b) =>
          b.actionFailure != null &&
          a.actionFailure != b.actionFailure &&
          ModalRoute.of(context)?.isCurrent == true,
      listener: (context, state) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(state.actionFailure!.text(l10n)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
            child: Row(
              children: [
                FilledButton.icon(
                  onPressed: () async {
                    if (await showTechnicianForm(context) && context.mounted) {
                      _refreshBoard(context);
                    }
                  },
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: Text(l10n.newTechnician),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: switch (state.status) {
              TechniciansStatus.loading => const Center(
                child: CircularProgressIndicator(),
              ),
              TechniciansStatus.failure => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(state.failure?.text(l10n) ?? l10n.genericError),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: context.read<TechniciansCubit>().load,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
              TechniciansStatus.ready => _Table(
                accounts: state.accounts,
                busy: state.busy,
                onAction: (a, action) => _onAction(context, a, action),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({
    required this.accounts,
    required this.busy,
    required this.onAction,
  });

  final List<TechnicianAccount> accounts;
  final bool busy;
  final void Function(TechnicianAccount, _Action) onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    if (accounts.isEmpty) return Center(child: Text(l10n.noTechnicians));

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        Widget row(List<Widget> cells) => Row(
          children: [
            Expanded(flex: 3, child: cells[0]),
            Expanded(flex: 3, child: cells[1]),
            if (!compact) Expanded(flex: 2, child: cells[2]),
            SizedBox(width: 110, child: cells[3]),
            SizedBox(width: 48, child: cells[4]),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
              child: DefaultTextStyle.merge(
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                child: row([
                  Text(l10n.fieldName),
                  Text(l10n.emailLabel),
                  Text(l10n.fieldPhone),
                  Text(l10n.colOpenWorkOrders),
                  const SizedBox.shrink(),
                ]),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                itemCount: accounts.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final a = accounts[i];
                  final nameStyle = theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: a.active ? null : scheme.onSurfaceVariant,
                  );
                  return Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: row([
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(a.fullName, style: nameStyle),
                          if (!a.active)
                            Chip(
                              label: Text(l10n.inactive),
                              visualDensity: VisualDensity.compact,
                              labelStyle: theme.textTheme.labelSmall,
                            ),
                        ],
                      ),
                      Text(
                        a.email,
                        style: muted,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(a.phone ?? '–', style: muted),
                      Text('${a.openWorkOrders}'),
                      PopupMenuButton<_Action>(
                        enabled: !busy,
                        tooltip: l10n.moreActions,
                        onSelected: (action) => onAction(a, action),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: _Action.edit,
                            child: Text(l10n.editTechnician),
                          ),
                          PopupMenuItem(
                            value: _Action.resetPassword,
                            child: Text(l10n.resetPassword),
                          ),
                          if (a.active)
                            PopupMenuItem(
                              value: _Action.deactivate,
                              child: Text(
                                l10n.deactivate,
                                style: TextStyle(color: scheme.error),
                              ),
                            )
                          else
                            PopupMenuItem(
                              value: _Action.activate,
                              child: Text(l10n.activate),
                            ),
                        ],
                      ),
                    ]),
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
