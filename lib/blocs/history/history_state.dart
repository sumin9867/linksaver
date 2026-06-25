part of 'history_bloc.dart';

enum HistoryStatus { initial, loading, loaded, failure }

class HistoryState extends Equatable {
  final HistoryStatus status;
  final List<DownloadItem> items;
  final String? error;

  const HistoryState({
    this.status = HistoryStatus.initial,
    this.items = const [],
    this.error,
  });

  HistoryState copyWith({
    HistoryStatus? status,
    List<DownloadItem>? items,
    String? error,
    bool clearError = false,
  }) {
    return HistoryState(
      status: status ?? this.status,
      items: items ?? this.items,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [status, items, error];
}
