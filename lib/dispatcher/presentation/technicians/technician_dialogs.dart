import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/l10n.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../failure_text.dart';
import 'technicians_cubit.dart';

/// Creates a technician account, or edits [editing]'s name and phone.
/// Resolves to true once saved.
Future<bool> showTechnicianForm(
  BuildContext context, {
  TechnicianAccount? editing,
}) async {
  final cubit = context.read<TechniciansCubit>()..clearError();
  final saved = await showDialog<NewTechnician?>(
    context: context,
    barrierDismissible: false,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _TechnicianFormDialog(editing: editing),
    ),
  );
  if (saved == null) return false;
  if (editing == null && context.mounted) {
    await _showCredentials(context, saved.email, saved.password);
  }
  return true;
}

/// Sets a new password for [account]. Resolves to true once changed.
Future<bool> showResetPassword(
  BuildContext context,
  TechnicianAccount account,
) async {
  final cubit = context.read<TechniciansCubit>()..clearError();
  final password = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _ResetPasswordDialog(account: account),
    ),
  );
  if (password == null) return false;
  if (context.mounted) {
    await _showCredentials(context, account.email, password);
  }
  return true;
}

class _TechnicianFormDialog extends StatefulWidget {
  const _TechnicianFormDialog({this.editing});

  final TechnicianAccount? editing;

  @override
  State<_TechnicianFormDialog> createState() => _TechnicianFormDialogState();
}

class _TechnicianFormDialogState extends State<_TechnicianFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.editing?.fullName);
  late final _email = TextEditingController(text: widget.editing?.email);
  late final _phone = TextEditingController(text: widget.editing?.phone);
  final _password = TextEditingController(
    text: TechniciansCubit.generatePassword(),
  );

  bool get _creating => widget.editing == null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final cubit = context.read<TechniciansCubit>();
    final technician = NewTechnician(
      fullName: _name.text,
      email: _email.text.trim(),
      phone: _phone.text,
      password: _password.text,
    );
    final editing = widget.editing;
    final ok = editing == null
        ? await cubit.create(technician)
        : await cubit.update(editing, fullName: _name.text, phone: _phone.text);
    if (ok && mounted) Navigator.pop(context, technician);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = context.watch<TechniciansCubit>().state;
    final busy = state.busy;
    const gap = SizedBox(height: 16);
    return AlertDialog(
      title: Text(_creating ? l10n.newTechnician : l10n.editTechnician),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  enabled: !busy,
                  autofocus: true,
                  decoration: InputDecoration(labelText: l10n.fieldName),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? l10n.nameRequired
                      : null,
                ),
                gap,
                TextFormField(
                  controller: _email,
                  enabled: !busy && _creating,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: l10n.emailLabel),
                  validator: (v) =>
                      RegExp(
                        r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                      ).hasMatch((v ?? '').trim())
                      ? null
                      : l10n.emailInvalid,
                ),
                gap,
                TextFormField(
                  controller: _phone,
                  enabled: !busy,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: l10n.fieldPhone),
                ),
                if (_creating) ...[
                  gap,
                  _PasswordField(controller: _password, enabled: !busy),
                ],
                if (state.actionFailure != null) ...[
                  gap,
                  Text(
                    state.actionFailure!.text(l10n),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_creating ? l10n.create : l10n.save),
        ),
      ],
    );
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({required this.account});

  final TechnicianAccount account;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController(
    text: TechniciansCubit.generatePassword(),
  );

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await context.read<TechniciansCubit>().resetPassword(
      widget.account,
      _password.text,
    );
    if (ok && mounted) Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<TechniciansCubit>().state;
    final busy = state.busy;
    return AlertDialog(
      title: Text('${l10n.resetPassword} · ${widget.account.fullName}'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PasswordField(
                controller: _password,
                enabled: !busy,
                label: l10n.newPassword,
              ),
              if (state.actionFailure != null) ...[
                const SizedBox(height: 16),
                Text(
                  state.actionFailure!.text(l10n),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: Text(l10n.resetPassword),
        ),
      ],
    );
  }
}

/// Visible on purpose: the office hands this password over.
class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.controller,
    required this.enabled,
    this.label,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextFormField(
      controller: controller,
      enabled: enabled,
      autocorrect: false,
      enableSuggestions: false,
      style: const TextStyle(fontFamily: 'monospace'),
      decoration: InputDecoration(
        labelText: label ?? l10n.initialPassword,
        helperText: l10n.passwordTooShort,
        suffixIcon: IconButton(
          tooltip: l10n.generatePassword,
          icon: const Icon(Icons.casino_outlined),
          onPressed: enabled
              ? () => controller.text = TechniciansCubit.generatePassword()
              : null,
        ),
      ),
      validator: (v) =>
          (v == null || v.length < TechniciansCubit.minPasswordLength)
          ? l10n.passwordTooShort
          : null,
    );
  }
}

/// Shows the sign-in details once so the office can pass them on.
Future<void> _showCredentials(
  BuildContext context,
  String email,
  String password,
) {
  final l10n = context.l10n;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.technicianCreatedTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.technicianCreatedBody),
            const SizedBox(height: 16),
            SelectableText(
              '${l10n.emailLabel}: $email\n${l10n.passwordLabel}: $password',
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(
                text:
                    '${l10n.emailLabel}: $email\n'
                    '${l10n.passwordLabel}: $password',
              ),
            );
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(l10n.copied)));
            }
          },
          icon: const Icon(Icons.copy),
          label: Text(l10n.copy),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.done),
        ),
      ],
    ),
  );
}
