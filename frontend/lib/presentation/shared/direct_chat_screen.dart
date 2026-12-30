import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

const _chatBackendApiUrl = String.fromEnvironment(
  'BACKEND_API_URL',
  defaultValue: 'https://nusaniaga-api.vercel.app',
);

class DirectChatHelper {
  static const _primary = Color(0xFF2563EB);

  static String _formatRupiah(int amount) {
    final s = amount.toString();
    final buf = StringBuffer('Rp ');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  static bool isMissingTableError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('direct_conversations') ||
        msg.contains('direct_messages') ||
        msg.contains('pgrst205') ||
        msg.contains('42p01');
  }

  /// Buka ruang chat langsung antara Pembeli dan Penjual dari halaman produk.
  static Future<void> openProductChat(
    BuildContext context, {
    required Map<String, dynamic> product,
  }) async {
    final client = Supabase.instance.client;
    final currentUser = client.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan login terlebih dahulu.')),
      );
      return;
    }

    final sellerId = (product['seller_id'] ?? '').toString().trim();
    if (sellerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data penjual tidak tersedia.')),
      );
      return;
    }
    if (sellerId == currentUser.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ini adalah produk dari toko Anda sendiri.')),
      );
      return;
    }

    final productId = (product['id'] ?? '').toString().trim();
    final productName = (product['name'] ?? 'Produk').toString().trim();
    final productPrice = product['price'] is num
        ? (product['price'] as num).toInt()
        : int.tryParse('${product['price'] ?? 0}') ?? 0;
    final productImage = (product['image_url'] ?? '').toString().trim();
    var storeName = (product['_store_name'] ?? '').toString().trim();

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: _primary),
      ),
    );

    try {
      // Ambil nama toko / pembeli agar header obrolan rapi.
      String buyerName = (currentUser.userMetadata?['full_name'] ??
              currentUser.email ??
              'Pembeli')
          .toString()
          .trim();
      try {
        final profile = await client
            .from('profiles')
            .select('full_name')
            .eq('id', currentUser.id)
            .maybeSingle();
        final pName = (profile?['full_name'] ?? '').toString().trim();
        if (pName.isNotEmpty) buyerName = pName;
      } catch (_) {}

      if (storeName.isEmpty) {
        try {
          final biz = await client
              .from('businesses')
              .select('name')
              .eq('owner_id', sellerId)
              .limit(1)
              .maybeSingle();
          storeName = (biz?['name'] ?? '').toString().trim();
        } catch (_) {}
      }
      if (storeName.isEmpty) {
        try {
          final sellerProf = await client
              .from('profiles')
              .select('full_name')
              .eq('id', sellerId)
              .maybeSingle();
          storeName = (sellerProf?['full_name'] ?? 'Penjual').toString().trim();
        } catch (_) {
          storeName = 'Penjual';
        }
      }

      // Cari percakapan yang sudah ada untuk kombinasi (pembeli, penjual, produk).
      var convQuery = client
          .from('direct_conversations')
          .select('*')
          .eq('buyer_id', currentUser.id)
          .eq('seller_id', sellerId);
      convQuery = productId.isEmpty
          ? convQuery.isFilter('product_id', null)
          : convQuery.eq('product_id', productId);
      var conv = await convQuery.maybeSingle();

      if (conv == null) {
        conv = await client
            .from('direct_conversations')
            .insert({
              'buyer_id': currentUser.id,
              'seller_id': sellerId,
              'product_id': productId.isEmpty ? null : productId,
              'product_name': productName,
              'product_price': productPrice,
              'product_image_url': productImage,
              'store_name': storeName,
              'buyer_name': buyerName,
            })
            .select('*')
            .single();
      } else {
        // Perbarui nama & metadata produk yang sama jika berubah.
        conv = await client
            .from('direct_conversations')
            .update({
              'product_name': productName,
              'product_price': productPrice,
              'product_image_url': productImage,
              'store_name': storeName,
              'buyer_name': buyerName,
            })
            .eq('id', conv['id'])
            .select('*')
            .single();
      }

      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DirectChatRoomScreen(
            conversation: Map<String, dynamic>.from(conv!),
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final msg = isMissingTableError(e)
          ? 'Tabel chat belum tersedia. Jalankan direct_chat_migration.sql di Supabase SQL Editor.'
          : 'Gagal membuka chat: $e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  /// Buka ruang chat langsung dari Penawaran Masuk, Penawaran Aktif, atau AI
  /// (mendukung sisi Pembeli maupun Penjual, termasuk resolusi otomatis via
  /// `requestId`, `offerId`, atau `orderId`).
  static Future<void> openDirectChat(
    BuildContext context, {
    String? buyerId,
    String? sellerId,
    String? requestId,
    String? offerId,
    String? orderId,
    String? productId,
    String? productName,
    int productPrice = 0,
    String? productImage,
    String? storeName,
    String? buyerName,
  }) async {
    final client = Supabase.instance.client;
    final currentUser = client.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan login terlebih dahulu.')),
      );
      return;
    }

    var resolvedBuyerId = (buyerId ?? '').trim();
    var resolvedSellerId = (sellerId ?? '').trim();
    var resolvedRequestId = (requestId ?? '').trim();
    var resolvedProductId = (productId ?? '').trim();
    var resolvedProductName = (productName ?? '').trim();
    var resolvedProductPrice = productPrice;
    var resolvedProductImage = (productImage ?? '').trim();
    var resolvedStoreName = (storeName ?? '').trim();
    var resolvedBuyerName = (buyerName ?? '').trim();

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: _primary),
      ),
    );

    try {
      // Resolusi via offerId bila berasal dari kartu AI / penawaran.
      final cleanOfferId = (offerId ?? '').trim();
      if (cleanOfferId.isNotEmpty &&
          (resolvedSellerId.isEmpty || resolvedRequestId.isEmpty)) {
        try {
          final offerRow = await client
              .from('seller_offers')
              .select('seller_id,request_id,product_id,offered_price')
              .eq('id', cleanOfferId)
              .maybeSingle();
          if (offerRow != null) {
            if (resolvedSellerId.isEmpty) {
              resolvedSellerId = (offerRow['seller_id'] ?? '').toString().trim();
            }
            if (resolvedRequestId.isEmpty) {
              resolvedRequestId =
                  (offerRow['request_id'] ?? '').toString().trim();
            }
            if (resolvedProductId.isEmpty && offerRow['product_id'] != null) {
              resolvedProductId = offerRow['product_id'].toString().trim();
            }
            if (resolvedProductPrice <= 0 && offerRow['offered_price'] is num) {
              resolvedProductPrice =
                  (offerRow['offered_price'] as num).toInt();
            }
          }
        } catch (_) {}
      }

      // Resolusi via orderId bila berasal dari pesanan AI.
      final cleanOrderId = (orderId ?? '').trim();
      if (cleanOrderId.isNotEmpty &&
          (resolvedSellerId.isEmpty || resolvedBuyerId.isEmpty)) {
        try {
          final orderRow = await client
              .from('orders')
              .select(
                'buyer_id,seller_id,product_id,product_name,total,total_amount',
              )
              .eq('id', cleanOrderId)
              .maybeSingle();
          if (orderRow != null) {
            if (resolvedBuyerId.isEmpty) {
              resolvedBuyerId = (orderRow['buyer_id'] ?? '').toString().trim();
            }
            if (resolvedSellerId.isEmpty) {
              resolvedSellerId = (orderRow['seller_id'] ?? '').toString().trim();
            }
            if (resolvedProductId.isEmpty && orderRow['product_id'] != null) {
              resolvedProductId = orderRow['product_id'].toString().trim();
            }
            if (resolvedProductName.isEmpty &&
                orderRow['product_name'] != null) {
              resolvedProductName = orderRow['product_name'].toString().trim();
            }
            if (resolvedProductPrice <= 0) {
              final rawTotal = orderRow['total'] ?? orderRow['total_amount'];
              if (rawTotal is num) resolvedProductPrice = rawTotal.toInt();
            }
          }
        } catch (_) {}
      }

      // Resolusi pembeli via requestId bila berasal dari Penawaran Aktif.
      if (resolvedRequestId.isNotEmpty &&
          (resolvedBuyerId.isEmpty || resolvedProductName.isEmpty)) {
        try {
          final reqRow = await client
              .from('buyer_requests')
              .select('buyer_id,buyer_name,product_name,budget')
              .eq('id', resolvedRequestId)
              .maybeSingle();
          if (reqRow != null) {
            if (resolvedBuyerId.isEmpty) {
              resolvedBuyerId = (reqRow['buyer_id'] ?? '').toString().trim();
            }
            if (resolvedBuyerName.isEmpty && reqRow['buyer_name'] != null) {
              resolvedBuyerName = reqRow['buyer_name'].toString().trim();
            }
            if (resolvedProductName.isEmpty && reqRow['product_name'] != null) {
              resolvedProductName = reqRow['product_name'].toString().trim();
            }
            if (resolvedProductPrice <= 0 && reqRow['budget'] is num) {
              resolvedProductPrice = (reqRow['budget'] as num).toInt();
            }
          }
        } catch (_) {}
      }

      // Tentukan peran user saat ini berdasarkan pihak yang sudah diketahui.
      if (resolvedBuyerId.isEmpty && resolvedSellerId.isNotEmpty) {
        resolvedBuyerId = currentUser.id;
      } else if (resolvedSellerId.isEmpty && resolvedBuyerId.isNotEmpty) {
        resolvedSellerId = currentUser.id;
      }

      if (resolvedBuyerId.isEmpty || resolvedSellerId.isEmpty) {
        if (!context.mounted) return;
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data akun lawan bicara belum tersedia untuk chat.'),
          ),
        );
        return;
      }
      if (resolvedBuyerId == resolvedSellerId) {
        if (!context.mounted) return;
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tidak dapat membuka chat dengan akun sendiri.'),
          ),
        );
        return;
      }

      if (resolvedProductName.isEmpty) resolvedProductName = 'Produk';

      // Ambil nama pembeli & toko bila belum terisi.
      if (resolvedBuyerName.isEmpty) {
        try {
          final p = await client
              .from('profiles')
              .select('full_name')
              .eq('id', resolvedBuyerId)
              .maybeSingle();
          resolvedBuyerName = (p?['full_name'] ?? '').toString().trim();
        } catch (_) {}
      }
      if (resolvedBuyerName.isEmpty) {
        resolvedBuyerName = resolvedBuyerId == currentUser.id
            ? (currentUser.userMetadata?['full_name'] ??
                    currentUser.email ??
                    'Pembeli')
                .toString()
                .trim()
            : 'Pembeli';
      }

      if (resolvedStoreName.isEmpty) {
        try {
          final biz = await client
              .from('businesses')
              .select('name')
              .eq('owner_id', resolvedSellerId)
              .limit(1)
              .maybeSingle();
          resolvedStoreName = (biz?['name'] ?? '').toString().trim();
        } catch (_) {}
      }
      if (resolvedStoreName.isEmpty) {
        try {
          final sellerProf = await client
              .from('profiles')
              .select('full_name')
              .eq('id', resolvedSellerId)
              .maybeSingle();
          resolvedStoreName =
              (sellerProf?['full_name'] ?? '').toString().trim();
        } catch (_) {}
      }
      if (resolvedStoreName.isEmpty) resolvedStoreName = 'Penjual';

      // Lengkapi foto produk jika ada productId.
      if (resolvedProductId.isNotEmpty && resolvedProductImage.isEmpty) {
        try {
          final prod = await client
              .from('products')
              .select('image_url,name')
              .eq('id', resolvedProductId)
              .maybeSingle();
          if (prod != null) {
            resolvedProductImage =
                (prod['image_url'] ?? '').toString().trim();
            if (resolvedProductName == 'Produk' &&
                (prod['name'] ?? '').toString().trim().isNotEmpty) {
              resolvedProductName = prod['name'].toString().trim();
            }
          }
        } catch (_) {}
      }

      var convQuery = client
          .from('direct_conversations')
          .select('*')
          .eq('buyer_id', resolvedBuyerId)
          .eq('seller_id', resolvedSellerId);
      convQuery = resolvedProductId.isEmpty
          ? convQuery.isFilter('product_id', null)
          : convQuery.eq('product_id', resolvedProductId);
      var conv = await convQuery.maybeSingle();

      if (conv == null) {
        conv = await client
            .from('direct_conversations')
            .insert({
              'buyer_id': resolvedBuyerId,
              'seller_id': resolvedSellerId,
              'product_id':
                  resolvedProductId.isEmpty ? null : resolvedProductId,
              'product_name': resolvedProductName,
              'product_price': resolvedProductPrice,
              'product_image_url': resolvedProductImage,
              'store_name': resolvedStoreName,
              'buyer_name': resolvedBuyerName,
            })
            .select('*')
            .single();
      } else {
        conv = await client
            .from('direct_conversations')
            .update({
              'product_name': resolvedProductName,
              'product_price': resolvedProductPrice,
              if (resolvedProductImage.isNotEmpty)
                'product_image_url': resolvedProductImage,
              'store_name': resolvedStoreName,
              'buyer_name': resolvedBuyerName,
            })
            .eq('id', conv['id'])
            .select('*')
            .single();
      }

      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DirectChatRoomScreen(
            conversation: Map<String, dynamic>.from(conv!),
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final msg = isMissingTableError(e)
          ? 'Tabel chat belum tersedia. Jalankan direct_chat_migration.sql di Supabase SQL Editor.'
          : 'Gagal membuka chat: $e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }
}

/// Tombol ikon chat untuk AppBar Pembeli & Penjual dengan badge pesan belum dibaca.
class DirectChatIconButton extends StatefulWidget {
  const DirectChatIconButton({
    super.key,
    this.iconColor = const Color(0xFF475569),
  });

  final Color iconColor;

  @override
  State<DirectChatIconButton> createState() => _DirectChatIconButtonState();
}

class _DirectChatIconButtonState extends State<DirectChatIconButton> {
  int _unreadCount = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadUnread();
    _timer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => _loadUnread(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadUnread() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows = await client
          .from('direct_messages')
          .select('id')
          .eq('is_read', false)
          .neq('sender_id', uid);
      if (!mounted) return;
      setState(() => _unreadCount = (rows as List).length);
    } catch (_) {
      // Abaikan diam-diam jika migrasi SQL belum dijalankan atau offline.
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Chat Penjual & Pembeli',
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const DirectChatInboxScreen()),
        );
        _loadUnread();
      },
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.chat_bubble_outline_rounded, color: widget.iconColor, size: 22),
          if (_unreadCount > 0)
            Positioned(
              right: -6,
              top: -5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.4),
                ),
                alignment: Alignment.center,
                child: Text(
                  _unreadCount > 99 ? '99+' : '$_unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Daftar seluruh percakapan langsung pengguna (Pembeli maupun Penjual).
class DirectChatInboxScreen extends StatefulWidget {
  const DirectChatInboxScreen({super.key});

  @override
  State<DirectChatInboxScreen> createState() => _DirectChatInboxScreenState();
}

class _DirectChatInboxScreenState extends State<DirectChatInboxScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _bg = Color(0xFFF4F7FC);

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _conversations = const [];
  Map<String, Map<String, String>> _peerProfiles = const {};
  Map<String, int> _unreadByConv = const {};
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadConversations();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _loadConversations(silent: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadConversations({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Silakan login terlebih dahulu.';
      });
      return;
    }

    try {
      final rows = await client
          .from('direct_conversations')
          .select('*')
          .or('buyer_id.eq.$uid,seller_id.eq.$uid')
          .order('last_message_at', ascending: false);

      final list = List<Map<String, dynamic>>.from(
        (rows as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((c) => (c['last_message'] ?? '').toString().trim().isNotEmpty),
      );

      // Ambil nama & foto profil asli lawan bicara lewat RPC aman
      final peerProfiles = <String, Map<String, String>>{};
      try {
        final peers = await client.rpc('get_direct_chat_peers');
        if (peers is List) {
          for (final p in peers) {
            if (p is Map) {
              final pid = (p['user_id'] ?? '').toString().trim();
              if (pid.isNotEmpty) {
                peerProfiles[pid] = {
                  'full_name': (p['full_name'] ?? '').toString().trim(),
                  'avatar_url': (p['avatar_url'] ?? '').toString().trim(),
                };
              }
            }
          }
        }
      } catch (_) {}

      final unreadMap = <String, int>{};
      try {
        final unreadRows = await client
            .from('direct_messages')
            .select('conversation_id')
            .eq('is_read', false)
            .neq('sender_id', uid);
        for (final row in (unreadRows as List)) {
          final cid = (row['conversation_id'] ?? '').toString();
          if (cid.isNotEmpty) {
            unreadMap[cid] = (unreadMap[cid] ?? 0) + 1;
          }
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _conversations = list;
        _peerProfiles = peerProfiles;
        _unreadByConv = unreadMap;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (silent) return;
      setState(() {
        _loading = false;
        _error = DirectChatHelper.isMissingTableError(e)
            ? 'Fitur chat langsung belum diaktifkan di database. Jalankan file backend/supabase/direct_chat_migration.sql di Supabase SQL Editor.'
            : 'Gagal memuat daftar chat: $e';
      });
    }
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day}/${dt.month}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Pesan Langsung',
          style: TextStyle(
            color: _navy,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: _navy),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: () => _loadConversations(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _primary))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 48,
                          color: _muted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _muted, fontSize: 14),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _primary),
                          onPressed: () => _loadConversations(),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _conversations.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEFF6FF),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.forum_outlined,
                                size: 34,
                                color: _primary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Belum ada percakapan',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _navy,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Buka halaman detail produk lalu tekan ikon Chat untuk bertanya langsung ke penjual.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: _muted),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _loadConversations(),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _conversations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final conv = _conversations[idx];
                          final convId = (conv['id'] ?? '').toString();
                          final isBuyer = conv['buyer_id'] == uid;
                          final peerId = (isBuyer
                                  ? conv['seller_id']
                                  : conv['buyer_id'])
                              .toString();
                          final peerProfile = _peerProfiles[peerId];
                          final peerAvatarUrl =
                              peerProfile?['avatar_url'] ?? '';
                          final profileName = peerProfile?['full_name'] ?? '';
                          final storedName = (isBuyer
                                  ? conv['store_name']
                                  : conv['buyer_name'])
                              ?.toString()
                              .trim();
                          final displayPeer =
                              (storedName != null && storedName.isNotEmpty)
                                  ? storedName
                                  : (profileName.isNotEmpty
                                      ? profileName
                                      : (isBuyer ? 'Penjual' : 'Pembeli'));
                          final lastMsg =
                              (conv['last_message'] ?? '').toString().trim();
                          final prodName =
                              (conv['product_name'] ?? '').toString().trim();
                          final unread = _unreadByConv[convId] ?? 0;

                          return Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DirectChatRoomScreen(
                                      conversation: conv,
                                      initialPeerAvatarUrl: peerAvatarUrl,
                                      initialPeerName: displayPeer,
                                    ),
                                  ),
                                );
                                _loadConversations(silent: true);
                              },
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: unread > 0
                                        ? const Color(0xFF93C5FD)
                                        : _border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    _ChatPeerAvatar(
                                      size: 46,
                                      avatarUrl: peerAvatarUrl,
                                      isStoreFallback: isBuyer,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  displayPeer,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14.5,
                                                    color: _navy,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                _formatTime(
                                                  conv['last_message_at']
                                                      ?.toString(),
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: unread > 0
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: unread > 0
                                                      ? _primary
                                                      : _muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (prodName.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              'Produk: $prodName',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: _primary,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  lastMsg.isNotEmpty
                                                      ? lastMsg
                                                      : 'Belum ada pesan',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: unread > 0
                                                        ? const Color(0xFF1E293B)
                                                        : _muted,
                                                    fontWeight: unread > 0
                                                        ? FontWeight.w600
                                                        : FontWeight.w400,
                                                  ),
                                                ),
                                              ),
                                              if (unread > 0) ...[
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: _primary,
                                                    borderRadius:
                                                        BorderRadius.circular(12),
                                                  ),
                                                  child: Text(
                                                    '$unread',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

/// Ruang chat 1-on-1 Pembeli <-> Penjual.
class DirectChatRoomScreen extends StatefulWidget {
  const DirectChatRoomScreen({
    super.key,
    required this.conversation,
    this.initialPeerAvatarUrl = '',
    this.initialPeerName = '',
  });

  final Map<String, dynamic> conversation;
  final String initialPeerAvatarUrl;
  final String initialPeerName;

  @override
  State<DirectChatRoomScreen> createState() => _DirectChatRoomScreenState();
}

class _DirectChatRoomScreenState extends State<DirectChatRoomScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _bg = Color(0xFFF4F7FC);

  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  bool _loading = true;
  bool _sending = false;
  String? _error;
  List<Map<String, dynamic>> _messages = const [];
  String _peerAvatarUrl = '';
  Timer? _pollTimer;
  Map<String, dynamic>? _replyingTo;
  Map<String, dynamic>? _editingMessage;

  String get _convId => (widget.conversation['id'] ?? '').toString();
  String get _myId => Supabase.instance.client.auth.currentUser?.id ?? '';
  bool get _isBuyer => widget.conversation['buyer_id'] == _myId;
  String get _peerId =>
      (_isBuyer ? widget.conversation['seller_id'] : widget.conversation['buyer_id'])
          .toString();

  String get _peerName {
    if (widget.initialPeerName.trim().isNotEmpty) {
      return widget.initialPeerName.trim();
    }
    final raw = (_isBuyer
            ? widget.conversation['store_name']
            : widget.conversation['buyer_name'])
        ?.toString()
        .trim();
    if (raw != null && raw.isNotEmpty) return raw;
    return _isBuyer ? 'Penjual' : 'Pembeli';
  }

  @override
  void initState() {
    super.initState();
    _peerAvatarUrl = widget.initialPeerAvatarUrl.trim();
    _loadPeerAvatar();
    _loadMessages();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _loadMessages(silent: true),
    );
  }

  Future<void> _loadPeerAvatar() async {
    if (_peerId.isEmpty) return;
    try {
      final peers = await Supabase.instance.client.rpc('get_direct_chat_peers');
      if (peers is List) {
        for (final p in peers) {
          if (p is Map && (p['user_id'] ?? '').toString() == _peerId) {
            final url = (p['avatar_url'] ?? '').toString().trim();
            if (mounted && url != _peerAvatarUrl) {
              setState(() => _peerAvatarUrl = url);
            }
            return;
          }
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final client = Supabase.instance.client;
    try {
      final rows = await client
          .from('direct_messages')
          .select('*')
          .eq('conversation_id', _convId)
          .order('created_at', ascending: true);

      final list = List<Map<String, dynamic>>.from(
        (rows as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );

      final hasUnreadIncoming = list.any(
        (m) => m['sender_id'] != _myId && m['is_read'] != true,
      );
      if (hasUnreadIncoming && _myId.isNotEmpty) {
        try {
          await client
              .from('direct_messages')
              .update({'is_read': true})
              .eq('conversation_id', _convId)
              .neq('sender_id', _myId)
              .eq('is_read', false);
        } catch (_) {}
      }

      final shouldScroll = !silent || list.length > _messages.length;
      if (!mounted) return;
      setState(() {
        _messages = list;
        _loading = false;
        _error = null;
      });
      if (shouldScroll) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _loading = false;
        _error = DirectChatHelper.isMissingTableError(e)
            ? 'Tabel chat belum tersedia di Supabase.'
            : 'Gagal memuat pesan: $e';
      });
    }
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _msgCtrl.text).trim();
    if (text.isEmpty || _sending || _myId.isEmpty) return;

    final editing = preset == null ? _editingMessage : null;
    final replying = preset == null && editing == null ? _replyingTo : null;

    setState(() => _sending = true);
    if (preset == null) {
      _msgCtrl.clear();
      _editingMessage = null;
      _replyingTo = null;
    }

    final client = Supabase.instance.client;
    try {
      if (editing != null) {
        final editId = (editing['id'] ?? '').toString();
        try {
          await client.from('direct_messages').update({
            'body': text,
            'is_edited': true,
            'edited_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('id', editId).eq('sender_id', _myId);
        } catch (e) {
          final lower = e.toString().toLowerCase();
          if (lower.contains('is_edited') ||
              lower.contains('edited_at') ||
              lower.contains('pgrst204') ||
              lower.contains('42703')) {
            await client
                .from('direct_messages')
                .update({'body': text})
                .eq('id', editId)
                .eq('sender_id', _myId);
          } else {
            rethrow;
          }
        }
        // Sinkronkan pratinjau pesan terakhir di daftar inbox bila yang diedit adalah pesan terakhir.
        if (_messages.isNotEmpty &&
            (_messages.last['id'] ?? '').toString() == editId) {
          try {
            await client
                .from('direct_conversations')
                .update({'last_message': text}).eq('id', _convId);
          } catch (_) {}
        }
      } else {
        final insertPayload = <String, dynamic>{
          'conversation_id': _convId,
          'sender_id': _myId,
          'body': text,
        };
        if (replying != null) {
          final replyId = (replying['id'] ?? '').toString();
          final replySenderIsMe = replying['sender_id'] == _myId;
          final replySenderName = replySenderIsMe ? 'Anda' : _peerName;
          final replyBody = (replying['body'] ?? '').toString().trim();
          if (replyId.isNotEmpty) insertPayload['reply_to_id'] = replyId;
          insertPayload['reply_to_body'] = replyBody.length > 140
              ? '${replyBody.substring(0, 140)}...'
              : replyBody;
          insertPayload['reply_to_sender_name'] = replySenderName;
        }

        try {
          await client.from('direct_messages').insert(insertPayload);
        } catch (e) {
          final lower = e.toString().toLowerCase();
          if (replying != null &&
              (lower.contains('reply_to_') ||
                  lower.contains('pgrst204') ||
                  lower.contains('42703'))) {
            // Fallback bila kolom balasan belum ditambahkan di Supabase
            await client.from('direct_messages').insert({
              'conversation_id': _convId,
              'sender_id': _myId,
              'body': text,
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Pesan terkirim. Jalankan update direct_chat_migration.sql di Supabase agar fitur balas tersimpan.',
                  ),
                ),
              );
            }
          } else {
            rethrow;
          }
        }

        await client.from('direct_conversations').update({
          'last_message': text,
          'last_message_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', _convId);

        // Picu push notification FCM di server agar HP lawan bicara tetap berbunyi walau app ditutup
        final token = client.auth.currentSession?.accessToken;
        if (token != null && token.isNotEmpty) {
          final uri = Uri.parse(
            _chatBackendApiUrl,
          ).resolve('/api/v1/notifications/push-chat');
          unawaited(
            http
                .post(
                  uri,
                  headers: {
                    'Authorization': 'Bearer $token',
                    'Content-Type': 'application/json',
                  },
                  body: jsonEncode({
                    'conversation_id': _convId,
                    'body': text,
                  }),
                )
                .timeout(const Duration(seconds: 8))
                .catchError((_) => http.Response('', 500)),
          );
        }
      }

      await _loadMessages(silent: true);
    } catch (e) {
      if (!mounted) return;
      if (preset == null && _msgCtrl.text.isEmpty) {
        _msgCtrl.text = text;
        if (editing != null) setState(() => _editingMessage = editing);
        if (replying != null) setState(() => _replyingTo = replying);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim pesan: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteMessage(Map<String, dynamic> msg) async {
    final msgId = (msg['id'] ?? '').toString();
    if (msgId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Hapus Pesan?'),
        content: const Text('Pesan ini akan dihapus dari obrolan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final client = Supabase.instance.client;
    try {
      try {
        await client.from('direct_messages').update({
          'body': 'Pesan telah dihapus',
          'is_deleted': true,
          'is_edited': false,
        }).eq('id', msgId).eq('sender_id', _myId);
      } catch (e) {
        final lower = e.toString().toLowerCase();
        if (lower.contains('is_deleted') ||
            lower.contains('pgrst204') ||
            lower.contains('42703')) {
          await client
              .from('direct_messages')
              .delete()
              .eq('id', msgId)
              .eq('sender_id', _myId);
        } else {
          rethrow;
        }
      }
      if (_messages.isNotEmpty &&
          (_messages.last['id'] ?? '').toString() == msgId) {
        try {
          await client
              .from('direct_conversations')
              .update({'last_message': 'Pesan telah dihapus'})
              .eq('id', _convId);
        } catch (_) {}
      }
      await _loadMessages(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal menghapus pesan (pastikan update direct_chat_migration.sql sudah dijalankan): $e',
          ),
        ),
      );
    }
  }

  void _showMessageActions(Map<String, dynamic> msg) {
    final isMe = msg['sender_id'] == _myId;
    final body = (msg['body'] ?? '').toString();
    final isDeleted =
        msg['is_deleted'] == true || body == 'Pesan telah dihapus';
    if (isDeleted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.reply_rounded, color: _primary),
                title: const Text('Balas'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  setState(() {
                    _editingMessage = null;
                    _replyingTo = msg;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: _navy),
                title: const Text('Salin Teks'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Clipboard.setData(ClipboardData(text: body));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Teks pesan disalin.')),
                  );
                },
              ),
              if (isMe) ...[
                ListTile(
                  leading: const Icon(Icons.edit_outlined, color: _primary),
                  title: const Text('Edit Pesan'),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    setState(() {
                      _replyingTo = null;
                      _editingMessage = msg;
                      _msgCtrl.text = body;
                      _msgCtrl.selection = TextSelection.fromPosition(
                        TextPosition(offset: _msgCtrl.text.length),
                      );
                    });
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFB91C1C),
                  ),
                  title: const Text(
                    'Hapus Pesan',
                    style: TextStyle(color: Color(0xFFB91C1C)),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _deleteMessage(msg);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatDateLabel(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(msgDay).inDays;
    if (diffDays == 0) return 'Hari ini';
    if (diffDays == 1) return 'Kemarin';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String _dateKey(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return '${dt.year}-${dt.month}-${dt.day}';
  }

  String _formatClock(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final prodName = (widget.conversation['product_name'] ?? '').toString().trim();
    final prodImg =
        (widget.conversation['product_image_url'] ?? '').toString().trim();
    final prodPrice = widget.conversation['product_price'] is num
        ? (widget.conversation['product_price'] as num).toInt()
        : int.tryParse('${widget.conversation['product_price'] ?? 0}') ?? 0;

    final quickPrompts = _isBuyer
        ? const [
            'Halo, apakah stok masih tersedia?',
            'Boleh nego harga untuk pembelian banyak?',
            'Kapan barang bisa dikirim?',
          ]
        : const [
            'Halo! Stok masih tersedia, silakan diorder.',
            'Boleh nego tipis, mau ambil berapa?',
            'Siap dikirim hari ini ya.',
          ];

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: _navy),
        titleSpacing: 0,
        title: Row(
          children: [
            _ChatPeerAvatar(
              size: 36,
              avatarUrl: _peerAvatarUrl,
              isStoreFallback: _isBuyer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _peerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: _navy,
                    ),
                  ),
                  Text(
                    _isBuyer ? 'Penjual Nusaniaga' : 'Pembeli Nusaniaga',
                    style: const TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: Column(
        children: [
          if (prodName.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 44,
                      height: 44,
                      color: const Color(0xFFEFF6FF),
                      child: prodImg.isNotEmpty
                          ? Image.network(
                              prodImg,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.inventory_2_outlined,
                                color: _primary,
                                size: 20,
                              ),
                            )
                          : const Icon(
                              Icons.inventory_2_outlined,
                              color: _primary,
                              size: 20,
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          prodName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: _navy,
                          ),
                        ),
                        if (prodPrice > 0)
                          Text(
                            DirectChatHelper._formatRupiah(prodPrice),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: _primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Text(
                    'Produk',
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: _primary))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _muted),
                          ),
                        ),
                      )
                    : _messages.isEmpty
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.waving_hand_outlined,
                                    size: 36,
                                    color: _primary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Mulai obrolan dengan $_peerName',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: _navy,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Pilih pesan cepat di bawah atau ketik pertanyaanmu.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 12.5, color: _muted),
                                  ),
                                  const SizedBox(height: 14),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.center,
                                    children: quickPrompts
                                        .map(
                                          (q) => ActionChip(
                                            backgroundColor: Colors.white,
                                            side: const BorderSide(
                                              color: Color(0xFFBFDBFE),
                                            ),
                                            label: Text(
                                              q,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: _primary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            onPressed: _sending
                                                ? null
                                                : () => _sendMessage(q),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                            itemCount: _messages.length,
                            itemBuilder: (context, idx) {
                              final msg = _messages[idx];
                              final isMe = msg['sender_id'] == _myId;
                              final body = (msg['body'] ?? '').toString();
                              final isRead = msg['is_read'] == true;
                              final isEdited = msg['is_edited'] == true;
                              final isDeleted = msg['is_deleted'] == true ||
                                  body == 'Pesan telah dihapus';
                              final replyBody =
                                  (msg['reply_to_body'] ?? '').toString().trim();
                              final replySender =
                                  (msg['reply_to_sender_name'] ?? '')
                                      .toString()
                                      .trim();
                              final createdIso = msg['created_at']?.toString();
                              final curDateKey = _dateKey(createdIso);
                              final prevDateKey = idx > 0
                                  ? _dateKey(
                                      _messages[idx - 1]['created_at']
                                          ?.toString(),
                                    )
                                  : '';
                              final showDateHeader = curDateKey.isNotEmpty &&
                                  curDateKey != prevDateKey;

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (showDateHeader)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE2E8F0),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            _formatDateLabel(createdIso),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF475569),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Align(
                                    alignment: isMe
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    child: _SwipeToReplyBubble(
                                      enabled: !isDeleted,
                                      onReply: () => setState(() {
                                        _editingMessage = null;
                                        _replyingTo = msg;
                                      }),
                                      child: GestureDetector(
                                        onLongPress: isDeleted
                                            ? null
                                            : () => _showMessageActions(msg),
                                        child: Container(
                                        constraints: BoxConstraints(
                                          maxWidth:
                                              MediaQuery.sizeOf(context).width *
                                                  0.75,
                                        ),
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.fromLTRB(
                                          13,
                                          9,
                                          13,
                                          7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDeleted
                                              ? (isMe
                                                  ? const Color(0xFFDBEAFE)
                                                  : const Color(0xFFF1F5F9))
                                              : (isMe ? _primary : Colors.white),
                                          borderRadius: BorderRadius.only(
                                            topLeft: const Radius.circular(16),
                                            topRight: const Radius.circular(16),
                                            bottomLeft:
                                                Radius.circular(isMe ? 16 : 4),
                                            bottomRight:
                                                Radius.circular(isMe ? 4 : 16),
                                          ),
                                          border: isMe && !isDeleted
                                              ? null
                                              : Border.all(color: _border),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: isMe
                                              ? CrossAxisAlignment.end
                                              : CrossAxisAlignment.start,
                                          children: [
                                            if (!isDeleted &&
                                                replyBody.isNotEmpty)
                                              Container(
                                                margin: const EdgeInsets.only(
                                                  bottom: 6,
                                                ),
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                  8,
                                                  5,
                                                  8,
                                                  5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: isMe
                                                      ? Colors.white.withValues(
                                                          alpha: 0.16,
                                                        )
                                                      : const Color(0xFFF1F5F9),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border(
                                                    left: BorderSide(
                                                      width: 3,
                                                      color: isMe
                                                          ? Colors.white70
                                                          : _primary,
                                                    ),
                                                  ),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    if (replySender.isNotEmpty)
                                                      Text(
                                                        replySender,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: isMe
                                                              ? Colors.white
                                                              : _primary,
                                                        ),
                                                      ),
                                                    Text(
                                                      replyBody,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color: isMe
                                                            ? Colors.white70
                                                            : _muted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            Text(
                                              isDeleted
                                                  ? 'Pesan telah dihapus'
                                                  : body,
                                              style: TextStyle(
                                                color: isDeleted
                                                    ? _muted
                                                    : (isMe
                                                        ? Colors.white
                                                        : const Color(
                                                            0xFF1E293B,
                                                          )),
                                                fontStyle: isDeleted
                                                    ? FontStyle.italic
                                                    : FontStyle.normal,
                                                fontSize: 14,
                                                height: 1.35,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (!isDeleted && isEdited) ...[
                                                  Text(
                                                    'diedit • ',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontStyle:
                                                          FontStyle.italic,
                                                      color: isMe
                                                          ? Colors.white70
                                                          : _muted,
                                                    ),
                                                  ),
                                                ],
                                                Text(
                                                  _formatClock(createdIso),
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: isDeleted
                                                        ? _muted
                                                        : (isMe
                                                            ? Colors.white70
                                                            : _muted),
                                                  ),
                                                ),
                                                if (isMe && !isDeleted) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    isRead
                                                        ? Icons.done_all_rounded
                                                        : Icons.done_rounded,
                                                    size: 13,
                                                    color: isRead
                                                        ? const Color(
                                                            0xFFBFDBFE,
                                                          )
                                                        : Colors.white70,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  ),
                                ],
                              );
                            },
                          ),
          ),
          if (_replyingTo != null || _editingMessage != null)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: const BoxDecoration(
                color: Color(0xFFEFF6FF),
                border: Border(top: BorderSide(color: Color(0xFFBFDBFE))),
              ),
              child: Row(
                children: [
                  Icon(
                    _editingMessage != null
                        ? Icons.edit_outlined
                        : Icons.reply_rounded,
                    size: 18,
                    color: _primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _editingMessage != null
                              ? 'Mengedit pesan'
                              : 'Membalas ${_replyingTo!['sender_id'] == _myId ? 'Anda' : _peerName}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _primary,
                          ),
                        ),
                        Text(
                          ((_editingMessage ?? _replyingTo)!['body'] ?? '')
                              .toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: _muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: _muted,
                    onPressed: () => setState(() {
                      if (_editingMessage != null) _msgCtrl.clear();
                      _editingMessage = null;
                      _replyingTo = null;
                    }),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: _border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: _editingMessage != null
                            ? 'Ubah pesan...'
                            : 'Tulis pesan ke $_peerName...',
                        hintStyle: const TextStyle(fontSize: 13.5, color: _muted),
                        filled: true,
                        fillColor: _bg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: _border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: _border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: _primary),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _primary,
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ),
                      onPressed: _sending ? null : () => _sendMessage(),
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 19),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwipeToReplyBubble extends StatefulWidget {
  const _SwipeToReplyBubble({
    required this.child,
    required this.onReply,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onReply;
  final bool enabled;

  @override
  State<_SwipeToReplyBubble> createState() => _SwipeToReplyBubbleState();
}

class _SwipeToReplyBubbleState extends State<_SwipeToReplyBubble> {
  static const _maxOffset = 60.0;
  static const _triggerOffset = 44.0;
  double _offset = 0;
  bool _triggered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final progress = (_offset / _triggerOffset).clamp(0.0, 1.0);
    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        if (details.delta.dx > 0 || _offset > 0) {
          final next = (_offset + details.delta.dx).clamp(0.0, _maxOffset);
          if (next >= _triggerOffset && !_triggered) {
            _triggered = true;
            HapticFeedback.lightImpact();
          }
          setState(() => _offset = next);
        }
      },
      onHorizontalDragEnd: (_) {
        if (_offset >= _triggerOffset) {
          widget.onReply();
        }
        setState(() {
          _offset = 0;
          _triggered = false;
        });
      },
      onHorizontalDragCancel: () {
        setState(() {
          _offset = 0;
          _triggered = false;
        });
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_offset > 4)
            Opacity(
              opacity: progress,
              child: Transform.scale(
                scale: 0.7 + (0.3 * progress),
                child: Container(
                  margin: const EdgeInsets.only(left: 6),
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDBEAFE),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF93C5FD)),
                  ),
                  child: const Icon(
                    Icons.reply_rounded,
                    size: 16,
                    color: Color(0xFF2563EB),
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: _offset == 0
                ? const Duration(milliseconds: 160)
                : Duration.zero,
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(_offset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _ChatPeerAvatar extends StatelessWidget {
  const _ChatPeerAvatar({
    required this.size,
    required this.avatarUrl,
    required this.isStoreFallback,
  });

  final double size;
  final String avatarUrl;
  final bool isStoreFallback;

  @override
  Widget build(BuildContext context) {
    final fallbackIcon = Container(
      color: const Color(0xFFE5E7EB),
      alignment: Alignment.center,
      child: Icon(
        isStoreFallback ? Icons.storefront_rounded : Icons.person_rounded,
        color: const Color(0xFF6B7280),
        size: size * 0.5,
      ),
    );

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(1.5),
      decoration: const BoxDecoration(
        color: Color(0xFFCBD5E1),
        shape: BoxShape.circle,
      ),
      child: ClipOval(
        child: SizedBox.expand(
          child: avatarUrl.trim().isNotEmpty
              ? Image.network(
                  avatarUrl.trim(),
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, _, _) => fallbackIcon,
                )
              : fallbackIcon,
        ),
      ),
    );
  }
}
