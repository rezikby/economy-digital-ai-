import 'package:flutter/material.dart';

import '../../data/models/complaint_models.dart';
import '../../data/repositories/notification_repository.dart';
import 'complaint_widgets.dart';

class NotificationBellButton extends StatefulWidget {
  const NotificationBellButton({
    super.key,
    this.repository,
    this.onOpenComplaint,
    this.iconColor = Colors.white,
    this.extraBadgeCount = 0,
    this.extraHeaderBuilder,
  });

  final NotificationRepository? repository;
  final void Function(String complaintId)? onOpenComplaint;
  final Color iconColor;
  final int extraBadgeCount;
  final Widget Function(BuildContext sheetContext)? extraHeaderBuilder;

  @override
  State<NotificationBellButton> createState() => _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<NotificationBellButton> {
  late final NotificationRepository _repository;
  NotificationsFeed _feed = const NotificationsFeed(items: [], unreadCount: 0);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? NotificationRepository();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    try {
      final feed = await _repository.fetchNotifications(limit: 25);
      if (!mounted) return;
      setState(() => _feed = feed);
    } catch (_) {
      // Abaikan kegagalan jaringan latar belakang agar UI tetap responsif.
    }
  }

  Future<void> _openSheet() async {
    await _loadNotifications();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final items = _feed.items;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.55,
            minChildSize: 0.35,
            maxChildSize: 0.85,
            builder: (_, scrollController) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Notifikasi In-App',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F2D6B),
                          ),
                        ),
                      ),
                      if (_feed.unreadCount > 0)
                        TextButton(
                          onPressed: () async {
                            await _repository.markAllRead();
                            await _loadNotifications();
                            if (sheetContext.mounted) setSheetState(() {});
                          },
                          child: const Text('Tandai dibaca'),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (widget.extraHeaderBuilder != null)
                        widget.extraHeaderBuilder!(sheetContext),
                      if (items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              'Belum ada notifikasi komplain.',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          ),
                        )
                      else
                        ...items.map(
                          (item) => Card(
                            elevation: 0,
                            color: item.isRead
                                ? Colors.white
                                : const Color(0xFFEFF6FF),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: item.isRead
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(0xFFBFDBFE),
                              ),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: item.isRead
                                    ? const Color(0xFFF1F5F9)
                                    : const Color(0xFFDBEAFE),
                                child: Icon(
                                  Icons.support_agent_outlined,
                                  color: item.isRead
                                      ? const Color(0xFF64748B)
                                      : const Color(0xFF2563EB),
                                ),
                              ),
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: item.isRead
                                      ? FontWeight.w600
                                      : FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 2),
                                  Text(
                                    item.body,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatComplaintDateTime(item.createdAt),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                if (!item.isRead) {
                                  await _repository.markRead(item.id);
                                  await _loadNotifications();
                                }
                                if (!sheetContext.mounted) return;
                                Navigator.pop(sheetContext);
                                if (item.entityType == 'complaint' &&
                                    item.entityId.isNotEmpty &&
                                    widget.onOpenComplaint != null) {
                                  widget.onOpenComplaint!(item.entityId);
                                }
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalBadge = _feed.unreadCount + widget.extraBadgeCount;
    return IconButton(
      tooltip: 'Notifikasi',
      onPressed: _openSheet,
      icon: Badge(
        isLabelVisible: totalBadge > 0,
        label: Text('$totalBadge'),
        child: Icon(Icons.notifications_outlined, color: widget.iconColor),
      ),
    );
  }
}
