part of 'share_bloc.dart';

abstract class ShareEvent extends Equatable {
  const ShareEvent();
  @override
  List<Object?> get props => [];
}

/// A URL arrived from the share sheet (cold or warm start).
class SharedLinkReceived extends ShareEvent {
  final String url;
  const SharedLinkReceived(this.url);
  @override
  List<Object?> get props => [url];
}

/// User dismissed the error state.
class ShareErrorCleared extends ShareEvent {
  const ShareErrorCleared();
}

/// "Copy caption again" tapped from a history card.
class CaptionRecopied extends ShareEvent {
  final String caption;
  const CaptionRecopied(this.caption);
  @override
  List<Object?> get props => [caption];
}
