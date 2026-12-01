import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/sync_issue.dart';
import '../../domain/repositories/sync_issue_repository.dart';
import 'sync_cubit.dart';

final class SyncIssuesState extends Equatable {
  const SyncIssuesState({this.loading = true, this.issues = const []});

  final bool loading;
  final List<SyncIssue> issues;

  @override
  List<Object?> get props => [loading, issues];
}

@injectable
class SyncIssuesCubit extends Cubit<SyncIssuesState> {
  SyncIssuesCubit(this._repository, this._sync)
    : super(const SyncIssuesState()) {
    _subscription = _repository.watchIssues().listen(
      (issues) => emit(SyncIssuesState(loading: false, issues: issues)),
    );
  }

  final SyncIssueRepository _repository;
  final SyncCubit _sync;
  late final StreamSubscription<List<SyncIssue>> _subscription;

  /// Sends the technician's values again on top of the server version.
  Future<void> keepMine(String id) async {
    await _repository.keepMine(id);
    unawaited(_sync.syncNow());
  }

  /// Drops the local change (also used to dismiss rejected changes).
  Future<void> acceptServer(String id) => _repository.acceptServer(id);

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
