import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/download_item.dart';
import 'supabase_config.dart';

/// Raised when link extraction fails. The [message] is safe to surface in the UI.
class ExtractionException implements Exception {
  final String message;
  const ExtractionException(this.message);
  @override
  String toString() => message;
}

/// Talks to Supabase: invokes the `extract-link` Edge Function and reads/writes
/// the `downloads` history table.
class ApiService {
  final SupabaseClient _client;

  ApiService(this._client);

  /// Calls the Edge Function which proxies to the external extractor service.
  /// Returns the `{ video_url, caption }` payload or throws [ExtractionException].
  Future<ExtractionResult> extractLink(String url) async {
    try {
      final response = await _client.functions.invoke(
        SupabaseConfig.extractFunctionName,
        body: {'url': url},
      );

      final status = response.status;
      final data = response.data;

      if (status != 200) {
        // The function returns `{ "error": "..." }` for handled failures.
        final message = (data is Map && data['error'] is String)
            ? data['error'] as String
            : 'Extraction failed (HTTP $status).';
        throw ExtractionException(message);
      }

      if (data is! Map) {
        throw const ExtractionException('Unexpected response from extractor.');
      }

      return ExtractionResult.fromJson(Map<String, dynamic>.from(data));
    } on FunctionException catch (e) {
      final details = e.details;
      final message = (details is Map && details['error'] is String)
          ? details['error'] as String
          : 'Could not reach the extraction service. Please try again.';
      throw ExtractionException(message);
    } on FormatException catch (e) {
      throw ExtractionException(e.message);
    } on ExtractionException {
      rethrow;
    } catch (_) {
      throw const ExtractionException(
        'Something went wrong while extracting the link.',
      );
    }
  }

  /// Persists a processed link to the user's history.
  Future<DownloadItem> saveDownload({
    required String userId,
    required String sourceUrl,
    required ExtractionResult extraction,
  }) async {
    final item = DownloadItem(
      id: '',
      userId: userId,
      sourceUrl: sourceUrl,
      videoUrl: extraction.videoUrl,
      caption: extraction.caption,
      createdAt: DateTime.now(),
    );

    final inserted = await _client
        .from('downloads')
        .insert(item.toInsertMap())
        .select()
        .single();

    return DownloadItem.fromMap(inserted);
  }

  /// Fetches the current user's download history, newest first.
  Future<List<DownloadItem>> fetchHistory(String userId) async {
    final rows = await _client
        .from('downloads')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return (rows as List)
        .map((r) => DownloadItem.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }
}
