import 'package:flutter/services.dart';

/// Thin wrapper around the system clipboard.
class ClipboardService {
  Future<void> copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }
}
