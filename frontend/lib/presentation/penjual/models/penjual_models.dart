class SellerProduct {
  const SellerProduct({
    required this.id,
    required this.sellerId,
    required this.name,
    required this.price,
    required this.stock,
    this.description,
    this.category,
    this.location, this.unit, this.minPrice, this.quality, this.distributionArea,
    this.imageUrl,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String sellerId;
  final String name;
  final String? description;
  final int price;
  final int stock;
  final String? category;
  final String? location; final String? unit; final int? minPrice; final String? quality; final String? distributionArea;
  final String? imageUrl;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory SellerProduct.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    final sellerIdValue = json['seller_id'];
    final nameValue = json['name'];
    final priceValue = json['price'];
    final stockValue = json['stock'];
    if (idValue == null ||
        sellerIdValue is! String ||
        nameValue is! String ||
        priceValue is! num ||
        stockValue is! num) {
      throw const FormatException('Format data produk tidak valid.');
    }
    return SellerProduct(
      id: idValue.toString(),
      sellerId: sellerIdValue,
      name: nameValue,
      description: json['description'] as String?,
      price: priceValue.toInt(),
      stock: stockValue.toInt(),
      category: json['category'] as String?,
      location: json['location'] as String?, unit: json['unit'] as String?, minPrice: json['min_price'] is num ? (json['min_price'] as num).toInt() : null, quality: json['quality'] as String?, distributionArea: json['distribution_area'] as String?,
      imageUrl: json['image_url'] as String?,
      isActive: json['is_active'] is bool ? json['is_active'] as bool : true,
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }
}

class SellerOrderItem {
  const SellerOrderItem({
    required this.id,
    required this.orderId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    required this.subtotal,
    this.productId,
  });

  final String id;
  final String orderId;
  final String? productId;
  final String productName;
  final int unitPrice;
  final int quantity;
  final int subtotal;

  factory SellerOrderItem.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    final orderIdValue = json['order_id'];
    final productNameValue = json['product_name'];
    final unitPriceValue = json['unit_price'];
    final quantityValue = json['quantity'];
    final subtotalValue = json['subtotal'];
    if (idValue == null ||
        orderIdValue == null ||
        productNameValue is! String ||
        unitPriceValue is! num ||
        quantityValue is! num ||
        subtotalValue is! num) {
      throw const FormatException('Format item pesanan tidak valid.');
    }
    return SellerOrderItem(
      id: idValue.toString(),
      orderId: orderIdValue.toString(),
      productId: json['product_id']?.toString(),
      productName: productNameValue,
      unitPrice: unitPriceValue.toInt(),
      quantity: quantityValue.toInt(),
      subtotal: subtotalValue.toInt(),
    );
  }
}

class SellerOrder {
  const SellerOrder({
    required this.id,
    required this.buyerId,
    required this.sellerId,
    required this.status,
    this.rawStatus,
    required this.total,
    required this.items,
    this.buyerName,
    this.shippingAddress,
    this.shippingLatitude,
    this.shippingLongitude,
    this.shippingLocationUpdatedAt,
    this.notes,
    this.courier,
    this.trackingNumber,
    this.cancelReason,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String buyerId;
  final String sellerId;
  final String? buyerName;
  final String status;
  final String? rawStatus;
  final int total;
  final String? shippingAddress;
  final double? shippingLatitude;
  final double? shippingLongitude;
  final DateTime? shippingLocationUpdatedAt;
  final String? notes;
  final String? courier;
  final String? trackingNumber;
  final String? cancelReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<SellerOrderItem> items;

  bool get isPaid =>
      (rawStatus ?? '').toUpperCase() == 'PAID' || paymentProofUrl != null;

  String? get paymentProofUrl {
    final raw = notes ?? '';
    final match = RegExp(r'https?://\S+').firstMatch(raw);
    return match?.group(0);
  }

  String get cleanNotes {
    final raw = notes ?? '';
    final cleaned = raw
        .replaceAll(
          RegExp(r'Bukti\s*transfer\s*:\s*https?://\S+', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'\s*\|\s*$'), '')
        .replaceAll(RegExp(r'^\s*\|\s*'), '')
        .trim();
    return cleaned;
  }

  factory SellerOrder.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    final buyerIdValue = json['buyer_id'];
    final sellerIdValue = json['seller_id'];
    final statusValue = json['status'];
    final totalValue = json['total'];
    final itemsValue = json['items'];
    if (idValue == null ||
        buyerIdValue is! String ||
        sellerIdValue is! String ||
        statusValue is! String ||
        totalValue is! num ||
        itemsValue is! List<dynamic>) {
      throw const FormatException('Format data pesanan tidak valid.');
    }
    return SellerOrder(
      id: idValue.toString(),
      buyerId: buyerIdValue,
      sellerId: sellerIdValue,
      buyerName: json['buyer_name'] as String?,
      status: statusValue,
      rawStatus: json['raw_status'] as String?,
      total: totalValue.toInt(),
      shippingAddress: json['shipping_address'] as String?,
      shippingLatitude: json['shipping_latitude'] is num
          ? (json['shipping_latitude'] as num).toDouble()
          : double.tryParse('${json['shipping_latitude'] ?? ''}'),
      shippingLongitude: json['shipping_longitude'] is num
          ? (json['shipping_longitude'] as num).toDouble()
          : double.tryParse('${json['shipping_longitude'] ?? ''}'),
      shippingLocationUpdatedAt: _parseDate(
        json['shipping_location_updated_at'],
      ),
      notes: json['notes'] as String?,
      courier: json['courier'] as String?,
      trackingNumber: json['tracking_number'] as String?,
      cancelReason: json['cancel_reason'] as String?,
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
      items: itemsValue
          .map((item) => SellerOrderItem.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class BuyerRequestItem {
  const BuyerRequestItem({
    required this.id,
    required this.buyerId,
    required this.productName,
    required this.category,
    required this.quantity,
    required this.location,
    required this.budget,
    required this.status,
    this.buyerName,
    this.notes,
    this.createdAt,
  });

  final String id;
  final String buyerId;
  final String? buyerName;
  final String productName;
  final String category;
  final int quantity;
  final String location;
  final int budget;
  final String status;
  final String? notes;
  final DateTime? createdAt;

  factory BuyerRequestItem.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    final buyerIdValue = json['buyer_id'];
    final productNameValue = json['product_name'];
    final quantityValue = json['quantity'];
    final budgetValue = json['budget'];
    final statusValue = json['status'];
    if (idValue == null ||
        buyerIdValue is! String ||
        productNameValue is! String ||
        quantityValue is! num ||
        budgetValue is! num ||
        statusValue is! String) {
      throw const FormatException('Format permintaan pembeli tidak valid.');
    }
    return BuyerRequestItem(
      id: idValue.toString(),
      buyerId: buyerIdValue,
      buyerName: json['buyer_name'] as String?,
      productName: productNameValue,
      category: (json['category'] as String?) ?? 'UMKM',
      quantity: quantityValue.toInt(),
      location: (json['location'] as String?) ?? '-',
      budget: budgetValue.toInt(),
      status: statusValue,
      notes: json['notes'] as String?,
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class SellerOffer {
  const SellerOffer({
    required this.id,
    required this.requestId,
    required this.sellerId,
    required this.offeredPrice,
    required this.offeredQuantity,
    required this.message,
    required this.status,
    this.productId,
    this.productName,
    this.requestProductName,
    this.requestBudget,
    this.requestLocation,
    this.expiresAt,
    this.createdAt,
  });

  final String id;
  final String requestId;
  final String sellerId;
  final String? productId;
  final int offeredPrice;
  final int offeredQuantity;
  final String message;
  final String status;
  final String? productName;
  final String? requestProductName;
  final int? requestBudget;
  final String? requestLocation;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  factory SellerOffer.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];
    final requestIdValue = json['request_id'];
    final sellerIdValue = json['seller_id'];
    final priceValue = json['offered_price'];
    final qtyValue = json['offered_quantity'];
    final statusValue = json['status'];
    if (idValue == null ||
        requestIdValue == null ||
        sellerIdValue is! String ||
        priceValue is! num ||
        qtyValue is! num ||
        statusValue is! String) {
      throw const FormatException('Format penawaran tidak valid.');
    }
    return SellerOffer(
      id: idValue.toString(),
      requestId: requestIdValue.toString(),
      sellerId: sellerIdValue,
      productId: json['product_id']?.toString(),
      offeredPrice: priceValue.toInt(),
      offeredQuantity: qtyValue.toInt(),
      message: (json['message'] as String?) ?? '',
      status: statusValue,
      productName: json['product_name'] as String?,
      requestProductName: json['request_product_name'] as String?,
      requestBudget: json['request_budget'] is num
          ? (json['request_budget'] as num).toInt()
          : null,
      requestLocation: json['request_location'] as String?,
      expiresAt: _parseDate(json['expires_at']),
      createdAt: _parseDate(json['created_at']),
    );
  }
}

class SellerOffersBundle {
  const SellerOffersBundle({
    required this.requests,
    required this.offers,
  });

  final List<BuyerRequestItem> requests;
  final List<SellerOffer> offers;

  factory SellerOffersBundle.fromJson(Map<String, dynamic> json) {
    final requestsValue = json['requests'];
    final offersValue = json['offers'];
    if (requestsValue is! List<dynamic> || offersValue is! List<dynamic>) {
      throw const FormatException('Format data penawaran aktif tidak valid.');
    }
    return SellerOffersBundle(
      requests: requestsValue
          .map(
            (item) => BuyerRequestItem.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
      offers: offersValue
          .map((item) => SellerOffer.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class TopProductStat {
  const TopProductStat({
    required this.productName,
    required this.unitsSold,
    required this.revenue,
    this.productId,
  });

  final String? productId;
  final String productName;
  final int unitsSold;
  final int revenue;

  factory TopProductStat.fromJson(Map<String, dynamic> json) {
    return TopProductStat(
      productId: json['product_id']?.toString(),
      productName: (json['product_name'] as String?) ?? 'Produk',
      unitsSold: (json['units_sold'] as num).toInt(),
      revenue: (json['revenue'] as num).toInt(),
    );
  }
}

class DailySalesPoint {
  const DailySalesPoint({
    required this.date,
    required this.ordersCount,
    required this.revenue,
  });

  final String date;
  final int ordersCount;
  final int revenue;

  factory DailySalesPoint.fromJson(Map<String, dynamic> json) {
    return DailySalesPoint(
      date: json['date'] as String,
      ordersCount: (json['orders_count'] as num).toInt(),
      revenue: (json['revenue'] as num).toInt(),
    );
  }
}

class SellerStoreStats {
  const SellerStoreStats({
    required this.periodDays,
    required this.totalProducts,
    required this.activeProducts,
    required this.outOfStockProducts,
    required this.lowStockProducts,
    required this.totalOrders,
    required this.ordersPending,
    required this.ordersProcessing,
    required this.ordersShipped,
    required this.ordersCompleted,
    required this.ordersCancelled,
    required this.totalRevenue,
    required this.pendingRevenue,
    required this.periodRevenue,
    required this.completionRate,
    required this.activeOffersCount,
    required this.topProducts,
    required this.dailySales,
  });

  final int periodDays;
  final int totalProducts;
  final int activeProducts;
  final int outOfStockProducts;
  final int lowStockProducts;
  final int totalOrders;
  final int ordersPending;
  final int ordersProcessing;
  final int ordersShipped;
  final int ordersCompleted;
  final int ordersCancelled;
  final int totalRevenue;
  final int pendingRevenue;
  final int periodRevenue;
  final double completionRate;
  final int activeOffersCount;
  final List<TopProductStat> topProducts;
  final List<DailySalesPoint> dailySales;

  factory SellerStoreStats.fromJson(Map<String, dynamic> json) {
    final topList = (json['top_products'] as List<dynamic>? ?? const [])
        .map((item) => TopProductStat.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
    final dailyList = (json['daily_sales'] as List<dynamic>? ?? const [])
        .map((item) => DailySalesPoint.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);

    return SellerStoreStats(
      periodDays: (json['period_days'] as num?)?.toInt() ?? 30,
      totalProducts: (json['total_products'] as num).toInt(),
      activeProducts: (json['active_products'] as num).toInt(),
      outOfStockProducts: (json['out_of_stock_products'] as num).toInt(),
      lowStockProducts: (json['low_stock_products'] as num).toInt(),
      totalOrders: (json['total_orders'] as num).toInt(),
      ordersPending: (json['orders_pending'] as num).toInt(),
      ordersProcessing: (json['orders_processing'] as num).toInt(),
      ordersShipped: (json['orders_shipped'] as num).toInt(),
      ordersCompleted: (json['orders_completed'] as num).toInt(),
      ordersCancelled: (json['orders_cancelled'] as num).toInt(),
      totalRevenue: (json['total_revenue'] as num).toInt(),
      pendingRevenue: (json['pending_revenue'] as num).toInt(),
      periodRevenue: (json['period_revenue'] as num).toInt(),
      completionRate: (json['completion_rate'] as num).toDouble(),
      activeOffersCount: (json['active_offers_count'] as num).toInt(),
      topProducts: topList,
      dailySales: dailyList,
    );
  }
}

class SellerAuditLog {
  const SellerAuditLog({
    required this.id,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.metadata,
    this.createdAt,
  });

  final String id;
  final String action;
  final String entityType;
  final String entityId;
  final Map<String, dynamic> metadata;
  final DateTime? createdAt;

  factory SellerAuditLog.fromJson(Map<String, dynamic> json) {
    return SellerAuditLog(
      id: json['id'].toString(),
      action: json['action'] as String,
      entityType: json['entity_type'] as String,
      entityId: json['entity_id'].toString(),
      metadata: (json['metadata'] as Map<String, dynamic>?) ?? const {},
      createdAt: _parseDate(json['created_at']),
    );
  }
}

DateTime? _parseDate(dynamic value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}
