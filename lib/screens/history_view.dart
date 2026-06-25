import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/auth/auth_bloc.dart';
import '../blocs/history/history_bloc.dart';
import '../blocs/share/share_bloc.dart';
import '../models/download_item.dart';

/// Scrollable list of the user's processed links.
class HistoryView extends StatelessWidget {
  const HistoryView({super.key});

  Future<void> _refresh(BuildContext context) async {
    final userId = context.read<AuthBloc>().state.user?.id;
    if (userId != null) {
      context.read<HistoryBloc>().add(HistoryRequested(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HistoryBloc, HistoryState>(
      builder: (context, state) {
        switch (state.status) {
          case HistoryStatus.initial:
          case HistoryStatus.loading:
            return const Center(child: CircularProgressIndicator());
          case HistoryStatus.failure:
            return _Message(
              icon: Icons.cloud_off,
              text: state.error ?? 'Could not load history.',
              actionLabel: 'Retry',
              onAction: () => _refresh(context),
            );
          case HistoryStatus.loaded:
            if (state.items.isEmpty) {
              return const _Message(
                icon: Icons.inbox_outlined,
                text:
                    'No saved links yet.\nShare a link into LinkSaver to get started.',
              );
            }
            return RefreshIndicator(
              onRefresh: () => _refresh(context),
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: state.items.length,
                itemBuilder: (context, i) =>
                    _DownloadCard(item: state.items[i]),
              ),
            );
        }
      },
    );
  }
}

class _DownloadCard extends StatelessWidget {
  final DownloadItem item;
  const _DownloadCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caption = item.caption.trim().isEmpty
        ? '(no caption)'
        : item.caption.trim();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail placeholder.
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.play_circle_outline,
                  color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatDate(item.createdAt),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.hintColor),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy caption again'),
                      onPressed: () => context
                          .read<ShareBloc>()
                          .add(CaptionRecopied(item.caption)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Message({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.hintColor),
            const SizedBox(height: 16),
            Text(text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(color: theme.hintColor)),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                  onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
