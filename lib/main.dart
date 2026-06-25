import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'blocs/auth/auth_bloc.dart';
import 'blocs/history/history_bloc.dart';
import 'blocs/share/share_bloc.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'services/api_service.dart';
import 'services/clipboard_service.dart';
import 'services/download_service.dart';
import 'services/notification_service.dart';
import 'services/share_service.dart';
import 'services/supabase_config.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!SupabaseConfig.isConfigured) {
    // Fail loudly during development if the env wasn't passed via --dart-define.
    runApp(const _ConfigError());
    return;
  }

  await Supabase.initialize(
    url: SupabaseConfig.supabaseUrl,
    // `anonKey` kept for compatibility across supabase_flutter 2.x (newer
    // versions rename it to `publishableKey`).
    // ignore: deprecated_member_use
    anonKey: SupabaseConfig.supabaseAnonKey,
  );

  // Set up tray notifications and ask for the runtime permission up front.
  final notificationService = NotificationService();
  await notificationService.init();
  await notificationService.requestPermission();

  runApp(LinkSaverApp(notificationService: notificationService));
}

class LinkSaverApp extends StatelessWidget {
  final NotificationService notificationService;

  const LinkSaverApp({super.key, required this.notificationService});

  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;

    // Services (simple manual DI).
    final apiService = ApiService(client);
    final downloadService = DownloadService();
    final clipboardService = ClipboardService();
    final shareService = ShareService();

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: apiService),
        RepositoryProvider.value(value: downloadService),
        RepositoryProvider.value(value: clipboardService),
        RepositoryProvider.value(value: shareService),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => AuthBloc(client)),
          BlocProvider(create: (_) => HistoryBloc(apiService)),
          BlocProvider(
            create: (_) => ShareBloc(
              api: apiService,
              downloads: downloadService,
              clipboard: clipboardService,
              share: shareService,
              notifications: notificationService,
              client: client,
            ),
          ),
        ],
        child: MaterialApp(
          title: 'LinkSaver',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: const _AuthGate(),
        ),
      ),
    );
  }
}

/// Shows the auth screen or the home screen depending on auth status.
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      buildWhen: (p, c) => p.status != c.status,
      builder: (context, state) {
        switch (state.status) {
          case AuthStatus.unknown:
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          case AuthStatus.authenticated:
            return const HomeScreen();
          case AuthStatus.unauthenticated:
            return const AuthScreen();
        }
      },
    );
  }
}

/// Rendered when the Supabase env vars are missing.
class _ConfigError extends StatelessWidget {
  const _ConfigError();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.settings_suggest, size: 56),
                SizedBox(height: 16),
                Text(
                  'Supabase is not configured.\n\n'
                  'Run with:\n'
                  '--dart-define=SUPABASE_URL=...\n'
                  '--dart-define=SUPABASE_ANON_KEY=...',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
