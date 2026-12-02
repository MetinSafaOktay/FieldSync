import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../domain/entities/dispatch_entities.dart';
import '../../domain/repositories/dispatch_repository.dart';

enum CustomersStatus { loading, ready, failure }

final class CustomersState extends Equatable {
  const CustomersState({
    this.status = CustomersStatus.loading,
    this.customers = const [],
    this.query = '',
    this.failure,
  });

  final CustomersStatus status;
  final List<Customer> customers;
  final String query;
  final Failure? failure;

  List<Customer> get visible {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return customers;
    return [
      for (final c in customers)
        if ([
          c.name,
          c.address,
          c.phone ?? '',
          c.email ?? '',
        ].any((v) => v.toLowerCase().contains(q)))
          c,
    ];
  }

  CustomersState copyWith({
    CustomersStatus? status,
    List<Customer>? customers,
    String? query,
    Failure? failure,
  }) => CustomersState(
    status: status ?? this.status,
    customers: customers ?? this.customers,
    query: query ?? this.query,
    failure: failure,
  );

  @override
  List<Object?> get props => [status, customers, query, failure];
}

/// The customer list. Saves happen in the customer form; their results are
/// merged in here so the list doesn't need to reload.
class CustomersCubit extends Cubit<CustomersState> {
  CustomersCubit(this._repository) : super(const CustomersState());

  final DispatchRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: CustomersStatus.loading));
    try {
      final customers = await _repository.customers();
      emit(state.copyWith(status: CustomersStatus.ready, customers: customers));
    } on Failure catch (f) {
      emit(state.copyWith(status: CustomersStatus.failure, failure: f));
    }
  }

  void setQuery(String query) => emit(state.copyWith(query: query));

  /// A customer was created or edited.
  void saved(Customer customer) {
    final others = state.customers.where((c) => c.id != customer.id);
    emit(
      state.copyWith(
        customers: [
          ...others,
          customer,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      ),
    );
  }
}
