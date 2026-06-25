part of 'share_bloc.dart';

enum ShareStatus {
  idle,
  extracting,
  downloading,
  success,
  captionCopied,
  failure,
}

class ShareState extends Equatable {
  final ShareStatus status;
  final String? sourceUrl;
  final String? caption;
  final DownloadItem? lastSaved;
  final String? error;

  const ShareState({
    this.status = ShareStatus.idle,
    this.sourceUrl,
    this.caption,
    this.lastSaved,
    this.error,
  });

  bool get isProcessing =>
      status == ShareStatus.extracting || status == ShareStatus.downloading;

  ShareState copyWith({
    ShareStatus? status,
    String? sourceUrl,
    String? caption,
    DownloadItem? lastSaved,
    String? error,
    bool clearError = false,
    bool clearLastSaved = false,
  }) {
    return ShareState(
      status: status ?? this.status,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      caption: caption ?? this.caption,
      lastSaved: clearLastSaved ? null : (lastSaved ?? this.lastSaved),
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [status, sourceUrl, caption, lastSaved?.id, error];
}
