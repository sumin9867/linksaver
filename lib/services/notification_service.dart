import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Shows download progress + completion notifications in the system tray.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'linksaver_downloads';
  static const _channelName = 'Downloads';
  static const _channelDesc = 'Video download progress and completion';

  /// One stable id so the progress notification is replaced (not stacked) by the
  /// completion notification.
  static const int _downloadId = 1001;

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    const androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(settings: initSettings);

    // Create the channel up front (Android 8+).
    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.high,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    _initialized = true;
  }

  /// Asks for the runtime notification permission (Android 13+). Safe to call
  /// repeatedly; a no-op if already granted.
  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Indeterminate "downloading" notification.
  Future<void> showDownloading() async {
    const details = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      ongoing: true,
      showProgress: true,
      indeterminate: true,
      onlyAlertOnce: true,
    );
    await _plugin.show(
      id: _downloadId,
      title: 'Saving video…',
      body: 'Downloading and saving to your gallery',
      notificationDetails: const NotificationDetails(android: details),
    );
  }

  /// Replaces the progress notification with a completion one.
  Future<void> showSaved() async {
    const details = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      ongoing: false,
      autoCancel: true,
    );
    await _plugin.show(
      id: _downloadId,
      title: 'Video saved',
      body: 'Saved to gallery · caption copied to clipboard',
      notificationDetails: const NotificationDetails(android: details),
    );
  }

  /// Replaces the progress notification with a failure one.
  Future<void> showFailed(String message) async {
    const details = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      ongoing: false,
      autoCancel: true,
    );
    await _plugin.show(
      id: _downloadId,
      title: 'Download failed',
      body: message,
      notificationDetails: const NotificationDetails(android: details),
    );
  }

  /// Clears the download notification.
  Future<void> cancel() => _plugin.cancel(id: _downloadId);
}
