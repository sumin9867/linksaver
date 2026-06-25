import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fluttertoast/fluttertoast.dart';

import '../blocs/auth/auth_bloc.dart';
import '../blocs/history/history_bloc.dart';
import '../blocs/share/share_bloc.dart';
import 'history_view.dart';

/// The signed-in landing screen: history list + a processing overlay that
/// reacts to links shared into the app.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Load history and consume any link the app was cold-launched with.
    final userId = context.read<AuthBloc>().state.user?.id;
    if (userId != null) {
      context.read<HistoryBloc>().add(HistoryRequested(userId));
    }
    context.read<ShareBloc>().checkInitialShare();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('LinkSaver'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () =>
                context.read<AuthBloc>().add(const AuthSignOutRequested()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showPasteLinkDialog(context),
        icon: const Icon(Icons.add_link),
        label: const Text('Paste link'),
      ),
      body: MultiBlocListener(
        listeners: [
          // Drive toasts + history updates off the share flow.
          BlocListener<ShareBloc, ShareState>(
            listenWhen: (p, c) => p.status != c.status,
            listener: _onShareStateChanged,
          ),
        ],
        child: Stack(
          children: [
            const HistoryView(),
            // Processing overlay (spinner) while a shared link is handled.
            BlocBuilder<ShareBloc, ShareState>(
              buildWhen: (p, c) => p.isProcessing != c.isProcessing,
              builder: (context, state) {
                if (!state.isProcessing) return const SizedBox.shrink();
                return _ProcessingOverlay(status: state.status);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Manual entry point for links — useful when an app (e.g. Instagram) doesn't
  /// offer LinkSaver in its share sheet. The user copies the link, taps "Paste
  /// link", and we run the exact same pipeline as a shared link.
  Future<void> _showPasteLinkDialog(BuildContext context) async {
    final shareBloc = context.read<ShareBloc>();
    final controller = TextEditingController();

    // Pre-fill from the clipboard if it looks like a URL.
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = clip?.text?.trim() ?? '';
    if (RegExp(r'https?://').hasMatch(clipText)) {
      controller.text = clipText;
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Paste a link'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'https://…',
              prefixIcon: Icon(Icons.link),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final url = controller.text.trim();
                final match = RegExp(r'https?://\S+').firstMatch(url);
                final link = match?.group(0) ?? url;
                if (link.startsWith('http')) {
                  shareBloc.add(SharedLinkReceived(link));
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Save video'),
            ),
          ],
        );
      },
    );
  }

  void _onShareStateChanged(BuildContext context, ShareState state) {
    switch (state.status) {
      case ShareStatus.success:
        Fluttertoast.showToast(
          msg: 'Video saved, caption copied!',
          toastLength: Toast.LENGTH_LONG,
          gravity: ToastGravity.BOTTOM,
        );
        if (state.lastSaved != null) {
          context.read<HistoryBloc>().add(HistoryItemAdded(state.lastSaved!));
        }
        break;
      case ShareStatus.captionCopied:
        Fluttertoast.showToast(msg: 'Caption copied!');
        break;
      case ShareStatus.failure:
        _showError(context, state.error ?? 'Something went wrong.');
        break;
      default:
        break;
    }
  }

  void _showError(BuildContext context, String message) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.error_outline, color: Colors.redAccent),
        title: const Text('Could not save link'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              context.read<ShareBloc>().add(const ShareErrorCleared());
              Navigator.of(ctx).pop();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _ProcessingOverlay extends StatelessWidget {
  final ShareStatus status;
  const _ProcessingOverlay({required this.status});

  @override
  Widget build(BuildContext context) {
    final label = status == ShareStatus.extracting
        ? 'Extracting link…'
        : 'Downloading video…';
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 20),
                  Text(label, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
