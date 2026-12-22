import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'cpaas_chat_repository.dart';
import 'chat_models.dart';

class ChatsState extends Equatable {
  const ChatsState({this.threads = const [], this.loading = false, this.error});

  final List<ChatThread> threads;
  final bool loading;
  final String? error;

  @override
  List<Object?> get props => [threads, loading, error];
}

class ChatsCubit extends Cubit<ChatsState> {
  ChatsCubit({ChatRepository? repository})
      : _repo = repository ?? CpaasChatRepository(),
        super(const ChatsState());

  final ChatRepository _repo;

  Future<void> load() async {
    emit(const ChatsState(loading: true));
    try {
      final threads = await _repo.loadThreads();
      emit(ChatsState(threads: threads));
    } catch (e) {
      emit(ChatsState(threads: const [], error: e.toString()));
    }
  }

  Future<CpaasSendReceipt?> send({
    required String to,
    required String body,
    bool consent = false,
  }) async {
    try {
      return await _repo.sendMessage(to: to, body: body, consent: consent);
    } catch (e) {
      emit(ChatsState(threads: state.threads, error: e.toString()));
      return null;
    }
  }
}
