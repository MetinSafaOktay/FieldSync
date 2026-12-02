import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';

enum FormStatus { loading, ready, submitting, saved, failure }

final class WorkOrderFormState extends Equatable {
  const WorkOrderFormState({
    this.status = FormStatus.loading,
    this.customers = const [],
    this.technicians = const [],
    this.failure,
  });

  final FormStatus status;
  final List<Customer> customers;
  final List<Technician> technicians;
  final Failure? failure;

  WorkOrderFormState copyWith({
    FormStatus? status,
    List<Customer>? customers,
    List<Technician>? technicians,
    Failure? failure,
  }) => WorkOrderFormState(
    status: status ?? this.status,
    customers: customers ?? this.customers,
    technicians: technicians ?? this.technicians,
    failure: failure,
  );

  @override
  List<Object?> get props => [status, customers, technicians, failure];
}

/// Creates a work order, or edits one that was loaded at [editing]'s version.
class WorkOrderFormCubit extends Cubit<WorkOrderFormState> {
  WorkOrderFormCubit(this._repository, {this.editing})
    : super(const WorkOrderFormState());

  final DispatchRepository _repository;
  final BoardWorkOrder? editing;

  bool get isEditing => editing != null;

  Future<void> load() async {
    try {
      final customers = await _repository.customers();
      final technicians = await _repository.technicians();
      emit(
        WorkOrderFormState(
          status: FormStatus.ready,
          customers: customers,
          technicians: technicians,
        ),
      );
    } on Failure catch (f) {
      emit(state.copyWith(status: FormStatus.failure, failure: f));
    }
  }

  /// A customer was created from within the form; offer it right away.
  void customerAdded(Customer customer) => emit(
    state.copyWith(
      customers: [...state.customers, customer]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    ),
  );

  Future<void> submit(WorkOrderDraft draft) async {
    if (state.status == FormStatus.submitting) return;
    emit(state.copyWith(status: FormStatus.submitting));
    try {
      final w = editing;
      if (w == null) {
        await _repository.create(draft);
      } else {
        await _repository.update(w.id, w.version, draft);
      }
      emit(state.copyWith(status: FormStatus.saved));
    } on Failure catch (f) {
      emit(state.copyWith(status: FormStatus.ready, failure: f));
    }
  }
}
