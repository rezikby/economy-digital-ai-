import 'package:flutter/material.dart';

const penjualBgColor = Color(0xFFF0F3F8);
const penjualPrimaryColor = Color(0xFF456BE8);
const penjualInkColor = Color(0xFF1E293B);
const penjualMutedColor = Color(0xFF64748B);
const penjualBorderColor = Color(0xFFE2E8F0);

enum PenjualNotificationType { info, success, warning, error }

void showPenjualNotification(
  BuildContext context,
  String message, {
  PenjualNotificationType type = PenjualNotificationType.info,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final (Color bg, IconData icon) = switch (type) {
    PenjualNotificationType.success => (
      const Color(0xFF15803D),
      Icons.check_circle_outline,
    ),
    PenjualNotificationType.warning => (
      const Color(0xFFB45309),
      Icons.warning_amber_rounded,
    ),
    PenjualNotificationType.error => (
      const Color(0xFFB91C1C),
      Icons.error_outline,
    ),
    PenjualNotificationType.info => (
      penjualPrimaryColor,
      Icons.notifications_active_outlined,
    ),
  };

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
}

class PenjualLoadingState extends StatelessWidget {
  const PenjualLoadingState({
    super.key,
    this.message = 'Memuat data toko...',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: penjualPrimaryColor),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: penjualMutedColor, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class PenjualEmptyState extends StatelessWidget {
  const PenjualEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: penjualBorderColor),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: const Color(0xFFE8EDFD),
                  child: Icon(icon, color: penjualPrimaryColor, size: 28),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: penjualInkColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: penjualMutedColor,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: penjualPrimaryColor,
                    ),
                    onPressed: onAction,
                    icon: const Icon(Icons.add),
                    label: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PenjualErrorState extends StatelessWidget {
  const PenjualErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Color(0xFFFEE2E2),
                  child: Icon(
                    Icons.cloud_off_outlined,
                    color: Color(0xFFB91C1C),
                    size: 28,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Gagal Memuat Data',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: penjualInkColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: penjualMutedColor,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: penjualPrimaryColor,
                  ),
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PenjualAlertBanner extends StatelessWidget {
  const PenjualAlertBanner({
    super.key,
    required this.message,
    this.icon = Icons.notifications_active_outlined,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EDFD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFC7D5FA)),
      ),
      child: Row(
        children: [
          Icon(icon, color: penjualPrimaryColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: penjualInkColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          if (onDismiss != null)
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: 'Tutup notifikasi',
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

String formatRupiah(int amount) {
  final raw = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final posFromRight = raw.length - i;
    buffer.write(raw[i]);
    if (posFromRight > 1 && posFromRight % 3 == 1) {
      buffer.write('.');
    }
  }
  final prefix = amount < 0 ? '-Rp ' : 'Rp ';
  return '$prefix$buffer';
}

String formatDateTimeShort(DateTime? dt) {
  if (dt == null) return '-';
  final local = dt.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}
