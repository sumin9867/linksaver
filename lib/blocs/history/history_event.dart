part of 'history_bloc.dart';

abstract class HistoryEvent extends Equatable {
  const HistoryEvent();
  @override
  List<Object?> get props => [];
}

class HistoryRequested extends HistoryEvent {
  final String userId;
  const HistoryRequested(this.userId);
  @override
  List<Object?> get props => [userId];
}

class HistoryItemAdded extends HistoryEvent {
  final DownloadItem item;
  const HistoryItemAdded(this.item);
  @override
  List<Object?> get props => [item.id];
}
