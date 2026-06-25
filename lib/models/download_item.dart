import 'package:equatable/equatable.dart';

/// A single processed link, mirroring a row in the Supabase `downloads` table.
class DownloadItem extends Equatable {
  final String id;
  final String userId;
  final String sourceUrl;
  final String videoUrl;
  final String caption;
  final DateTime createdAt;

  const DownloadItem({
    required this.id,
    required this.userId,
    required this.sourceUrl,
    required this.videoUrl,
    required this.caption,
    required this.createdAt,
  });

  /// Builds a [DownloadItem] from a Supabase row (Postgrest returns a Map).
  factory DownloadItem.fromMap(Map<String, dynamic> map) {
    return DownloadItem(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      sourceUrl: (map['source_url'] ?? '') as String,
      videoUrl: (map['video_url'] ?? '') as String,
      caption: (map['caption'] ?? '') as String,
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
    );
  }

  /// Payload for an insert. `id` and `created_at` are set by the database;
  /// `user_id` is populated server-side from the policy/default, but we send it
  /// explicitly so the row is attributed correctly.
  Map<String, dynamic> toInsertMap() {
    return {
      'user_id': userId,
      'source_url': sourceUrl,
      'video_url': videoUrl,
      'caption': caption,
    };
  }

  @override
  List<Object?> get props => [id, userId, sourceUrl, videoUrl, caption, createdAt];
}

/// Result returned by the `extract-link` Edge Function.
class ExtractionResult extends Equatable {
  final String videoUrl;
  final String caption;

  const ExtractionResult({required this.videoUrl, required this.caption});

  factory ExtractionResult.fromJson(Map<String, dynamic> json) {
    final videoUrl = json['video_url'];
    if (videoUrl is! String || videoUrl.isEmpty) {
      throw const FormatException('Extractor response missing "video_url".');
    }
    return ExtractionResult(
      videoUrl: videoUrl,
      caption: (json['caption'] ?? '') as String,
    );
  }

  @override
  List<Object?> get props => [videoUrl, caption];
}
