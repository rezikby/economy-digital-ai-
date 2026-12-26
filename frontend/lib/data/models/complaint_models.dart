import 'dart:convert';

const Map<String, String> complaintCategoryLabels = {
  'DAMAGED': 'Barang Rusak / Cacat',
  'NOT_AS_DESCRIBED': 'Tidak Sesuai Deskripsi',
  'MISSING_ITEM': 'Barang Kurang / Tidak Lengkap',
  'WRONG_ITEM': 'Salah Kirim Produk',
  'LATE_DELIVERY': 'Pengiriman Terlambat',
  'OTHER': 'Lainnya',
};

const Map<String, String> complaintStatusLabels = {
  'OPEN': 'Dibuka',
  'WAITING_SELLER': 'Menunggu Penjual',
  'WAITING_BUYER': 'Menunggu Pembeli',
  'UNDER_REVIEW': 'Ditinjau Admin',
  'RESOLVED': 'Selesai',
  'REJECTED': 'Ditolak',
  'CLOSED': 'Ditutup',
};

const Map<String, String> resolutionTypeLabels = {
  'REFUND': 'Pengembalian Dana (Refund)',
  'RESHIP': 'Pengiriman Ulang',
  'VOUCHER': 'Kompensasi Voucher',
  'CANCEL': 'Pembatalan Pesanan',
  'REJECT': 'Penolakan Komplain',
};

String complaintCategoryLabel(String code) =>
    complaintCategoryLabels[code.toUpperCase()] ?? code;

String complaintStatusLabel(String code) =>
    complaintStatusLabels[code.toUpperCase()] ?? code;

String resolutionTypeLabel(String code) =>
    resolutionTypeLabels[code.toUpperCase()] ?? code;

DateTime? _parseDate(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}

int _parseInt(Object? raw, [int fallback = 0]) {
  if (raw is num) return raw.toInt();
  if (raw is String) return num.tryParse(raw)?.toInt() ?? fallback;
  return fallback;
}

class ComplaintOrderSummary {
  const ComplaintOrderSummary({
    required this.id,
    this.status,
    this.total,
    this.productName,
    this.quantity,
    this.createdAt,
  });

  final String id;
  final String? status;
  final int? total;
  final String? productName;
  final int? quantity;
  final DateTime? createdAt;

  factory ComplaintOrderSummary.fromJson(Map<String, dynamic> json) {
    return ComplaintOrderSummary(
      id: '${json['id'] ?? ''}',
      status: json['status']?.toString(),
      total: json['total'] == null ? null : _parseInt(json['total']),
      productName: json['product_name']?.toString(),
      quantity: json['quantity'] == null ? null : _parseInt(json['quantity']),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class ComplaintItem {
  const ComplaintItem({
    required this.id,
    required this.ticketNumber,
    required this.orderId,
    required this.buyerId,
    required this.sellerId,
    required this.buyerName,
    required this.sellerName,
    required this.category,
    required this.categoryLabel,
    required this.title,
    required this.description,
    required this.status,
    required this.proposalStatus,
    required this.reopenedCount,
    this.estimatedResponseAt,
    this.slaDueAt,
    this.proposedResolutionType,
    this.proposedResolutionNote,
    this.proposedAt,
    this.decisionResolutionType,
    this.decisionNote,
    this.decidedAt,
    this.closedAt,
    this.createdAt,
    this.updatedAt,
    this.orderSummary,
  });

  final String id;
  final String ticketNumber;
  final String orderId;
  final String buyerId;
  final String sellerId;
  final String buyerName;
  final String sellerName;
  final String category;
  final String categoryLabel;
  final String title;
  final String description;
  final String status;
  final String proposalStatus;
  final int reopenedCount;
  final DateTime? estimatedResponseAt;
  final DateTime? slaDueAt;
  final String? proposedResolutionType;
  final String? proposedResolutionNote;
  final DateTime? proposedAt;
  final String? decisionResolutionType;
  final String? decisionNote;
  final DateTime? decidedAt;
  final DateTime? closedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final ComplaintOrderSummary? orderSummary;

  bool get isClosed => status.toUpperCase() == 'CLOSED';
  bool get hasActiveProposal => proposalStatus.toUpperCase() == 'PROPOSED';

  factory ComplaintItem.fromJson(Map<String, dynamic> json) {
    final rawOrderSummary = json['order_summary'];
    return ComplaintItem(
      id: '${json['id'] ?? ''}',
      ticketNumber: '${json['ticket_number'] ?? ''}',
      orderId: '${json['order_id'] ?? ''}',
      buyerId: '${json['buyer_id'] ?? ''}',
      sellerId: '${json['seller_id'] ?? ''}',
      buyerName: '${json['buyer_name'] ?? 'Pembeli'}',
      sellerName: '${json['seller_name'] ?? 'Penjual'}',
      category: '${json['category'] ?? 'OTHER'}'.toUpperCase(),
      categoryLabel:
          json['category_label']?.toString() ??
          complaintCategoryLabel('${json['category'] ?? 'OTHER'}'),
      title: '${json['title'] ?? ''}',
      description: '${json['description'] ?? ''}',
      status: '${json['status'] ?? 'OPEN'}'.toUpperCase(),
      proposalStatus: '${json['proposal_status'] ?? 'NONE'}'.toUpperCase(),
      reopenedCount: _parseInt(json['reopened_count']),
      estimatedResponseAt: _parseDate(json['estimated_response_at']),
      slaDueAt: _parseDate(json['sla_due_at']),
      proposedResolutionType: json['proposed_resolution_type']?.toString(),
      proposedResolutionNote: json['proposed_resolution_note']?.toString(),
      proposedAt: _parseDate(json['proposed_at']),
      decisionResolutionType: json['decision_resolution_type']?.toString(),
      decisionNote: json['decision_note']?.toString(),
      decidedAt: _parseDate(json['decided_at']),
      closedAt: _parseDate(json['closed_at']),
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
      orderSummary: rawOrderSummary is Map<String, dynamic>
          ? ComplaintOrderSummary.fromJson(rawOrderSummary)
          : null,
    );
  }
}

class ComplaintMessage {
  const ComplaintMessage({
    required this.id,
    required this.complaintId,
    required this.senderId,
    required this.senderRole,
    required this.senderName,
    required this.body,
    required this.isInternal,
    required this.messageType,
    this.createdAt,
  });

  final String id;
  final String complaintId;
  final String senderId;
  final String senderRole;
  final String senderName;
  final String body;
  final bool isInternal;
  final String messageType;
  final DateTime? createdAt;

  factory ComplaintMessage.fromJson(Map<String, dynamic> json) {
    return ComplaintMessage(
      id: '${json['id'] ?? ''}',
      complaintId: '${json['complaint_id'] ?? ''}',
      senderId: '${json['sender_id'] ?? ''}',
      senderRole: '${json['sender_role'] ?? ''}'.toLowerCase(),
      senderName: '${json['sender_name'] ?? json['sender_role'] ?? 'Pengguna'}',
      body: '${json['body'] ?? ''}',
      isInternal: json['is_internal'] == true,
      messageType: '${json['message_type'] ?? 'MESSAGE'}'.toUpperCase(),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class ComplaintAttachment {
  const ComplaintAttachment({
    required this.id,
    required this.complaintId,
    required this.uploaderId,
    required this.uploaderRole,
    required this.uploaderName,
    required this.fileName,
    required this.contentType,
    required this.fileSizeBytes,
    required this.moderationStatus,
    this.moderationNote,
    this.signedUrl,
    this.createdAt,
  });

  final String id;
  final String complaintId;
  final String uploaderId;
  final String uploaderRole;
  final String uploaderName;
  final String fileName;
  final String contentType;
  final int fileSizeBytes;
  final String moderationStatus;
  final String? moderationNote;
  final String? signedUrl;
  final DateTime? createdAt;

  bool get isImage => contentType.startsWith('image/');

  factory ComplaintAttachment.fromJson(Map<String, dynamic> json) {
    return ComplaintAttachment(
      id: '${json['id'] ?? ''}',
      complaintId: '${json['complaint_id'] ?? ''}',
      uploaderId: '${json['uploader_id'] ?? ''}',
      uploaderRole: '${json['uploader_role'] ?? ''}'.toLowerCase(),
      uploaderName:
          '${json['uploader_name'] ?? json['uploader_role'] ?? 'Pengguna'}',
      fileName: '${json['file_name'] ?? 'lampiran'}',
      contentType: '${json['content_type'] ?? ''}',
      fileSizeBytes: _parseInt(json['file_size_bytes']),
      moderationStatus: '${json['moderation_status'] ?? 'APPROVED'}'
          .toUpperCase(),
      moderationNote: json['moderation_note']?.toString(),
      signedUrl: json['signed_url']?.toString(),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class ComplaintEvent {
  const ComplaintEvent({
    required this.id,
    required this.complaintId,
    required this.actorRole,
    required this.actorName,
    required this.eventType,
    this.actorId,
    this.fromStatus,
    this.toStatus,
    this.note,
    this.createdAt,
  });

  final String id;
  final String complaintId;
  final String? actorId;
  final String actorRole;
  final String actorName;
  final String eventType;
  final String? fromStatus;
  final String? toStatus;
  final String? note;
  final DateTime? createdAt;

  factory ComplaintEvent.fromJson(Map<String, dynamic> json) {
    return ComplaintEvent(
      id: '${json['id'] ?? ''}',
      complaintId: '${json['complaint_id'] ?? ''}',
      actorId: json['actor_id']?.toString(),
      actorRole: '${json['actor_role'] ?? 'system'}'.toLowerCase(),
      actorName: '${json['actor_name'] ?? json['actor_role'] ?? 'Sistem'}',
      eventType: '${json['event_type'] ?? ''}'.toUpperCase(),
      fromStatus: json['from_status']?.toString(),
      toStatus: json['to_status']?.toString(),
      note: json['note']?.toString(),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class ComplaintDetail {
  const ComplaintDetail({
    required this.complaint,
    required this.messages,
    required this.attachments,
    required this.events,
  });

  final ComplaintItem complaint;
  final List<ComplaintMessage> messages;
  final List<ComplaintAttachment> attachments;
  final List<ComplaintEvent> events;

  factory ComplaintDetail.fromJson(Map<String, dynamic> json) {
    final rawComplaint = json['complaint'];
    final rawMessages = json['messages'];
    final rawAttachments = json['attachments'];
    final rawEvents = json['events'];
    if (rawComplaint is! Map<String, dynamic>) {
      throw const FormatException('Detail komplain tidak valid.');
    }
    return ComplaintDetail(
      complaint: ComplaintItem.fromJson(rawComplaint),
      messages: (rawMessages is List ? rawMessages : const [])
          .whereType<Map<String, dynamic>>()
          .map(ComplaintMessage.fromJson)
          .toList(growable: false),
      attachments: (rawAttachments is List ? rawAttachments : const [])
          .whereType<Map<String, dynamic>>()
          .map(ComplaintAttachment.fromJson)
          .toList(growable: false),
      events: (rawEvents is List ? rawEvents : const [])
          .whereType<Map<String, dynamic>>()
          .map(ComplaintEvent.fromJson)
          .toList(growable: false),
    );
  }
}

class AdminComplaintsPage {
  const AdminComplaintsPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
    required this.summary,
  });

  final List<ComplaintItem> items;
  final int total;
  final int limit;
  final int offset;
  final Map<String, int> summary;

  factory AdminComplaintsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final rawSummary = json['summary'];
    final summary = <String, int>{};
    if (rawSummary is Map) {
      for (final entry in rawSummary.entries) {
        summary['${entry.key}'.toUpperCase()] = _parseInt(entry.value);
      }
    }
    return AdminComplaintsPage(
      items: (rawItems is List ? rawItems : const [])
          .whereType<Map<String, dynamic>>()
          .map(ComplaintItem.fromJson)
          .toList(growable: false),
      total: _parseInt(json['total']),
      limit: _parseInt(json['limit'], 20),
      offset: _parseInt(json['offset']),
      summary: summary,
    );
  }
}

class InAppNotification {
  const InAppNotification({
    required this.id,
    required this.userId,
    required this.recipientRole,
    required this.type,
    required this.title,
    required this.body,
    required this.entityType,
    required this.entityId,
    required this.isRead,
    required this.metadata,
    this.readAt,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String recipientRole;
  final String type;
  final String title;
  final String body;
  final String entityType;
  final String entityId;
  final bool isRead;
  final Map<String, dynamic> metadata;
  final DateTime? readAt;
  final DateTime? createdAt;

  factory InAppNotification.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['metadata'];
    Map<String, dynamic> meta = const {};
    if (rawMeta is Map<String, dynamic>) {
      meta = rawMeta;
    } else if (rawMeta is String && rawMeta.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMeta);
        if (decoded is Map<String, dynamic>) meta = decoded;
      } catch (_) {}
    }
    return InAppNotification(
      id: '${json['id'] ?? ''}',
      userId: '${json['user_id'] ?? ''}',
      recipientRole: '${json['recipient_role'] ?? ''}'.toLowerCase(),
      type: '${json['type'] ?? ''}',
      title: '${json['title'] ?? ''}',
      body: '${json['body'] ?? ''}',
      entityType: '${json['entity_type'] ?? 'complaint'}',
      entityId: '${json['entity_id'] ?? ''}',
      isRead: json['is_read'] == true,
      metadata: meta,
      readAt: _parseDate(json['read_at']),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class NotificationsFeed {
  const NotificationsFeed({required this.items, required this.unreadCount});

  final List<InAppNotification> items;
  final int unreadCount;

  factory NotificationsFeed.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return NotificationsFeed(
      items: (rawItems is List ? rawItems : const [])
          .whereType<Map<String, dynamic>>()
          .map(InAppNotification.fromJson)
          .toList(growable: false),
      unreadCount: _parseInt(json['unread_count']),
    );
  }
}
