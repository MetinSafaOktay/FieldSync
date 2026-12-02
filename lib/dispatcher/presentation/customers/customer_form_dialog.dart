import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../../../core/error/failures.dart';
import '../../../core/l10n/l10n.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';
import '../failure_text.dart';

final class CustomerFormState extends Equatable {
  const CustomerFormState({this.submitting = false, this.saved, this.failure});

  final bool submitting;

  /// Set once the server accepted the save.
  final Customer? saved;
  final Failure? failure;

  @override
  List<Object?> get props => [submitting, saved, failure];
}

/// Creates a customer, or edits [editing] at the version it was loaded at.
class CustomerFormCubit extends Cubit<CustomerFormState> {
  CustomerFormCubit(this._repository, {this.editing})
    : super(const CustomerFormState());

  final DispatchRepository _repository;
  final Customer? editing;

  Future<void> submit(CustomerDraft draft) async {
    if (state.submitting) return;
    emit(const CustomerFormState(submitting: true));
    try {
      final c = editing;
      final saved = c == null
          ? await _repository.createCustomer(draft)
          : await _repository.updateCustomer(c.id, c.version, draft);
      emit(CustomerFormState(saved: saved));
    } on Failure catch (f) {
      emit(CustomerFormState(failure: f));
    }
  }
}

/// Opens the customer form. Resolves to the saved customer, or null if the
/// dialog was dismissed.
Future<Customer?> showCustomerForm(BuildContext context, {Customer? editing}) =>
    showDialog<Customer>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlocProvider(
        create: (_) =>
            CustomerFormCubit(getIt<DispatchRepository>(), editing: editing),
        child: const _CustomerFormDialog(),
      ),
    );

class _CustomerFormDialog extends StatefulWidget {
  const _CustomerFormDialog();

  @override
  State<_CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<_CustomerFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final Customer? _editing = context.read<CustomerFormCubit>().editing;
  late final _name = TextEditingController(text: _editing?.name);
  late final _address = TextEditingController(text: _editing?.address);
  late final _phone = TextEditingController(text: _editing?.phone);
  late final _email = TextEditingController(text: _editing?.email);

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<CustomerFormCubit>().submit(
      CustomerDraft(
        name: _name.text,
        address: _address.text,
        phone: _phone.text,
        email: _email.text,
      ),
    );
  }

  static bool _looksLikeEmail(String v) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    const gap = SizedBox(height: 16);
    return BlocConsumer<CustomerFormCubit, CustomerFormState>(
      listener: (context, state) {
        if (state.saved != null) Navigator.pop(context, state.saved);
      },
      builder: (context, state) {
        final busy = state.submitting;
        return AlertDialog(
          title: Text(_editing == null ? l10n.newCustomer : l10n.editCustomer),
          content: SizedBox(
            width: 480,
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
                      controller: _address,
                      enabled: !busy,
                      minLines: 1,
                      maxLines: 3,
                      decoration: InputDecoration(labelText: l10n.fieldAddress),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? l10n.addressRequired
                          : null,
                    ),
                    gap,
                    TextFormField(
                      controller: _phone,
                      enabled: !busy,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(labelText: l10n.fieldPhone),
                    ),
                    gap,
                    TextFormField(
                      controller: _email,
                      enabled: !busy,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(labelText: l10n.emailLabel),
                      validator: (v) =>
                          (v != null &&
                              v.trim().isNotEmpty &&
                              !_looksLikeEmail(v.trim()))
                          ? l10n.emailInvalid
                          : null,
                    ),
                    if (state.failure != null) ...[
                      gap,
                      Text(
                        state.failure!.text(l10n),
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
                  : Text(_editing == null ? l10n.create : l10n.save),
            ),
          ],
        );
      },
    );
  }
}
