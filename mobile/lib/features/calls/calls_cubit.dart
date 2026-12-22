import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../../core/constants.dart';
import '../hybrid/hybrid_models.dart';
import 'calls_repository.dart';

class CallsState extends Equatable {
  const CallsState({this.calls = const [], this.loading = false, this.error});

  final List<CallRecord> calls;
  final bool loading;
  final String? error;

  @override
  List<Object?> get props => [calls, loading, error];
}

class CallsCubit extends Cubit<CallsState> {
  CallsCubit({CallLogRepository? repository})
      : _repo = repository ??
            (AppConstants.b2bApiKey.isNotEmpty
                ? CpaasCallLogRepository()
                : ApiCallLogRepository()),
        super(const CallsState());

  final CallLogRepository _repo;

  Future<void> load() async {
    emit(const CallsState(loading: true));
    try {
      emit(CallsState(calls: await _repo.loadCalls()));
    } catch (e) {
      emit(CallsState(calls: const [], error: e.toString()));
    }
  }
}
