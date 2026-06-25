import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../models/download_item.dart';
import '../../services/api_service.dart';

part 'history_event.dart';
part 'history_state.dart';

/// Loads and refreshes the signed-in user's download history.
class HistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  final ApiService _api;

  HistoryBloc(this._api) : super(const HistoryState()) {
    on<HistoryRequested>(_onRequested);
    on<HistoryItemAdded>(_onItemAdded);
  }

  Future<void> _onRequested(
      HistoryRequested event, Emitter<HistoryState> emit) async {
    emit(state.copyWith(status: HistoryStatus.loading, clearError: true));
    try {
      final items = await _api.fetchHistory(event.userId);
      emit(state.copyWith(status: HistoryStatus.loaded, items: items));
    } catch (_) {
      emit(state.copyWith(
        status: HistoryStatus.failure,
        error: 'Could not load your history.',
      ));
    }
  }

  /// Prepends a freshly-saved item without a full refetch.
  void _onItemAdded(HistoryItemAdded event, Emitter<HistoryState> emit) {
    if (state.items.any((i) => i.id == event.item.id)) return;
    emit(state.copyWith(items: [event.item, ...state.items]));
  }
}
