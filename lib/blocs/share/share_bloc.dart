import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/download_item.dart';
import '../../services/api_service.dart';
import '../../services/clipboard_service.dart';
import '../../services/download_service.dart';
import '../../services/notification_service.dart';
import '../../services/share_service.dart';

part 'share_event.dart';
part 'share_state.dart';

/// Orchestrates the end-to-end flow for a shared link:
///   extract (Edge Function) → download + save video → copy caption → persist.
class ShareBloc extends Bloc<ShareEvent, ShareState> {
  final ApiService _api;
  final DownloadService _downloads;
  final ClipboardService _clipboard;
  final ShareService _share;
  final NotificationService _notifications;
  final SupabaseClient _client;

  StreamSubscription<String>? _shareSub;

  ShareBloc({
    required ApiService api,
    required DownloadService downloads,
    required ClipboardService clipboard,
    required ShareService share,
    required NotificationService notifications,
    required SupabaseClient client,
  })  : _api = api,
        _downloads = downloads,
        _clipboard = clipboard,
        _share = share,
        _notifications = notifications,
        _client = client,
        super(const ShareState()) {
    on<SharedLinkReceived>(_onLinkReceived);
    on<ShareErrorCleared>(_onErrorCleared);
    on<CaptionRecopied>(_onRecopy);

    // React to links shared while the app is already running.
    _shareSub = _share.sharedUrlStream.listen((url) {
      add(SharedLinkReceived(url));
    });
  }

  /// Call once after startup to consume a link the app was launched with.
  Future<void> checkInitialShare() async {
    final url = await _share.initialSharedUrl();
    if (url != null && url.isNotEmpty) {
      add(SharedLinkReceived(url));
    }
    _share.reset();
  }

  Future<void> _onLinkReceived(
      SharedLinkReceived event, Emitter<ShareState> emit) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      emit(state.copyWith(
        status: ShareStatus.failure,
        sourceUrl: event.url,
        error: 'Please sign in before saving a link.',
      ));
      return;
    }

    emit(state.copyWith(
      status: ShareStatus.extracting,
      sourceUrl: event.url,
      clearError: true,
      clearLastSaved: true,
    ));

    try {
      // 1. Extract via the Edge Function.
      final extraction = await _api.extractLink(event.url);

      // 2. Download the video and save to the gallery (with a tray notification).
      emit(state.copyWith(status: ShareStatus.downloading));
      await _notifications.showDownloading();
      await _downloads.downloadAndSaveToGallery(extraction.videoUrl);

      // 3. Copy the caption to the clipboard.
      await _clipboard.copy(extraction.caption);

      // 4. Update the notification to "saved".
      await _notifications.showSaved();

      // 5. Persist to history (non-fatal if it fails).
      DownloadItem? saved;
      try {
        saved = await _api.saveDownload(
          userId: user.id,
          sourceUrl: event.url,
          extraction: extraction,
        );
      } catch (_) {
        // History write failed but the user already has the video + caption.
      }

      emit(state.copyWith(
        status: ShareStatus.success,
        lastSaved: saved,
        caption: extraction.caption,
      ));
    } on ExtractionException catch (e) {
      await _notifications.showFailed(e.message);
      emit(state.copyWith(status: ShareStatus.failure, error: e.message));
    } on DownloadException catch (e) {
      await _notifications.showFailed(e.message);
      emit(state.copyWith(status: ShareStatus.failure, error: e.message));
    } catch (_) {
      const message = 'Something went wrong. Please try again.';
      await _notifications.showFailed(message);
      emit(state.copyWith(status: ShareStatus.failure, error: message));
    }
  }

  Future<void> _onRecopy(
      CaptionRecopied event, Emitter<ShareState> emit) async {
    await _clipboard.copy(event.caption);
    emit(state.copyWith(status: ShareStatus.captionCopied));
  }

  void _onErrorCleared(ShareErrorCleared event, Emitter<ShareState> emit) {
    emit(state.copyWith(status: ShareStatus.idle, clearError: true));
  }

  @override
  Future<void> close() {
    _shareSub?.cancel();
    return super.close();
  }
}
