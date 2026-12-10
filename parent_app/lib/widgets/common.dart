import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../l10n/l10n.dart';

// Older names kept so every screen speaks the same colours.
const kGood = AppColors.success;
const kBad = AppColors.danger;
const kWarn = AppColors.warning;
const kMuted = AppColors.muted;
const kLine = AppColors.line;

String errorText(Object e) =>
    e is ApiException ? tr(e.message) : tr('Something went wrong. Please try again.');

void showSnack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              color: error ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
}

/// Loads data with skeleton placeholders, a friendly error with retry, and pull-to-refresh.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SkeletonList();
    if (_error != null && _data == null) {
      return Center(
        child: EmptyState(
          icon: Icons.wifi_off_rounded,
          title: tr('Could not load'),
          message: errorText(_error!),
          action: FilledButton.tonal(
            onPressed: _reload,
            child: Text(tr('Try again')),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: widget.builder(context, _data as T, _reload),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => SectionHeader(text);
}

/// Voucher status as a coloured pill.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) => switch (status) {
    'paid' => Pill(tr('Paid'), tone: Tone.success, icon: Icons.check_rounded),
    'partial' => Pill(tr('Part paid'), tone: Tone.warning),
    'unpaid' => Pill(tr('Unpaid'), tone: Tone.danger),
    'void' => Pill(tr('Cancelled')),
    _ => Pill(status),
  };
}

/// Shows a confirm dialog; returns true if the parent confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: destructive
          ? const IconBadge(
              Icons.warning_amber_rounded,
              color: AppColors.danger,
              size: 56,
            )
          : null,
      title: Text(title, textAlign: destructive ? TextAlign.center : null),
      content: Text(message, textAlign: destructive ? TextAlign.center : null),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('Cancel')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: destructive
                    ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
                    : null,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  return ok ?? false;
}


/// Opens a link outside the app (browser, PDF viewer). Tests replace it to see what was opened.
Future<bool> Function(Uri) openExternal = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
