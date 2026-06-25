import 'dart:async';

import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Surfaces URLs shared into the app via the system share sheet.
///
/// Handles both launch paths:
///  - cold start (app launched by the share intent), and
///  - warm start (app already running when a link is shared).
class ShareService {
  final ReceiveSharingIntent _intent = ReceiveSharingIntent.instance;

  /// Emits each shared URL string as it arrives while the app is running.
  Stream<String> get sharedUrlStream => _intent
      .getMediaStream()
      .expand((files) => files)
      .map(_extractUrl)
      .where((url) => url != null)
      .cast<String>();

  /// Returns the URL the app was launched with (cold start), if any.
  Future<String?> initialSharedUrl() async {
    final files = await _intent.getInitialMedia();
    for (final file in files) {
      final url = _extractUrl(file);
      if (url != null) return url;
    }
    return null;
  }

  /// Tells the plugin we've consumed the initial intent so it isn't replayed.
  void reset() => _intent.reset();

  /// Shared text comes through as a [SharedMediaFile] of type
  /// [SharedMediaType.text] / [SharedMediaType.url]; the value is in `path`.
  String? _extractUrl(SharedMediaFile file) {
    if (file.type == SharedMediaType.text ||
        file.type == SharedMediaType.url) {
      return _firstUrlIn(file.path);
    }
    return null;
  }

  /// Pulls the first http(s) URL out of arbitrary shared text. Many apps share
  /// "Caption text… https://link" rather than a bare URL.
  static String? _firstUrlIn(String text) {
    final match = RegExp(r'https?://\S+').firstMatch(text);
    final raw = match?.group(0) ?? (text.trim().startsWith('http') ? text.trim() : null);
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }
}
