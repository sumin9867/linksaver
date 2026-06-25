import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:saver_gallery/saver_gallery.dart';

/// Raised when a download or gallery save fails. [message] is UI-safe.
class DownloadException implements Exception {
  final String message;
  const DownloadException(this.message);
  @override
  String toString() => message;
}

/// Downloads a remote video to local storage and saves it to the gallery.
class DownloadService {
  final http.Client _client;

  DownloadService([http.Client? client]) : _client = client ?? http.Client();

  /// Downloads [videoUrl] and saves it to the device gallery.
  /// Returns the gallery file name on success.
  Future<String> downloadAndSaveToGallery(String videoUrl) async {
    final bytes = await _download(videoUrl);

    final fileName = _fileNameFor(videoUrl);

    // Write to a temp file first (some platforms/savers want a real path).
    final tempDir = await getTemporaryDirectory();
    final tempFile = File('${tempDir.path}/$fileName');
    await tempFile.writeAsBytes(bytes, flush: true);

    // Save under DCIM so every gallery app (incl. Google Photos) shows it.
    // The Movies/ folder is often hidden or de-prioritized by gallery apps.
    final result = await SaverGallery.saveFile(
      filePath: tempFile.path,
      fileName: fileName,
      androidRelativePath: 'DCIM/LinkSaver',
      skipIfExists: false,
    );

    if (!result.isSuccess) {
      throw DownloadException(
        result.errorMessage?.isNotEmpty == true
            ? result.errorMessage!
            : 'Could not save the video to your gallery.',
      );
    }

    // Best-effort cleanup of the temp copy.
    try {
      await tempFile.delete();
    } catch (_) {/* ignore */}

    return fileName;
  }

  Future<List<int>> _download(String videoUrl) async {
    final uri = Uri.tryParse(videoUrl);
    if (uri == null || !uri.hasScheme) {
      throw const DownloadException('The video URL is invalid.');
    }

    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        throw DownloadException(
          'Failed to download the video (HTTP ${response.statusCode}).',
        );
      }
      if (response.bodyBytes.isEmpty) {
        throw const DownloadException('The downloaded video was empty.');
      }
      return response.bodyBytes;
    } on DownloadException {
      rethrow;
    } on SocketException {
      throw const DownloadException('No internet connection.');
    } catch (_) {
      throw const DownloadException('The download timed out or failed.');
    }
  }

  String _fileNameFor(String videoUrl) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = Uri.tryParse(videoUrl)?.path ?? '';
    final ext = path.contains('.') ? path.split('.').last.split('?').first : 'mp4';
    final safeExt = RegExp(r'^[a-zA-Z0-9]{2,4}$').hasMatch(ext) ? ext : 'mp4';
    return 'linksaver_$stamp.$safeExt';
  }
}
