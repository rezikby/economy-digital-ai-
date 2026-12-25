class AdminUsersPageData {
  const AdminUsersPageData({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<AdminUser> items;
  final int total;
  final int limit;
  final int offset;

  factory AdminUsersPageData.fromJson(Map<String, dynamic> json) {
    final itemsValue = json['items'];
    final totalValue = json['total'];
    final limitValue = json['limit'];
    final offsetValue = json['offset'];
    if (itemsValue is! List<dynamic> ||
        totalValue is! num ||
        limitValue is! num ||
        offsetValue is! num) {
      throw const FormatException('Data daftar pengguna tidak lengkap.');
    }
    return AdminUsersPageData(
      items: itemsValue
          .map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException('Data akun pengguna tidak valid.');
            }
            return AdminUser.fromJson(item);
          })
          .toList(growable: false),
      total: totalValue.toInt(),
      limit: limitValue.toInt(),
      offset: offsetValue.toInt(),
    );
  }
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.accountStatus,
    required this.isBuyer,
    required this.isSeller,
    required this.createdAt,
    this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String email;
  final String? phone;
  final String accountStatus;
  final bool isBuyer;
  final bool isSeller;
  final DateTime? createdAt;
  final String? avatarUrl;

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final fullName = json['full_name'];
    final email = json['email'];
    final phone = json['phone'];
    final accountStatus = json['account_status'];
    final isBuyer = json['is_buyer'];
    final isSeller = json['is_seller'];
    final createdAt = json['created_at'];
    final avatarUrl = json['avatar_url'];
    if (id is! String ||
        (fullName != null && fullName is! String) ||
        (email != null && email is! String) ||
        (phone != null && phone is! String) ||
        (avatarUrl != null && avatarUrl is! String) ||
        (accountStatus != null && accountStatus is! String) ||
        isBuyer is! bool ||
        isSeller is! bool ||
        (createdAt != null && createdAt is! String)) {
      throw const FormatException('Data akun pengguna tidak valid.');
    }
    return AdminUser(
      id: id,
      fullName: fullName as String? ?? '',
      email: email as String? ?? '',
      phone: phone as String?,
      accountStatus: accountStatus as String? ?? 'UNKNOWN',
      isBuyer: isBuyer,
      isSeller: isSeller,
      createdAt: createdAt == null ? null : DateTime.parse(createdAt as String),
      avatarUrl: avatarUrl as String?,
    );
  }
}

class AdminUserDetails {
  const AdminUserDetails({
    required this.profile,
    required this.businesses,
    required this.sellerApplications,
    required this.products,
    required this.totalProducts,
    required this.orders,
    required this.totalOrders,
  });

  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> businesses;
  final List<Map<String, dynamic>> sellerApplications;
  final List<Map<String, dynamic>> products;
  final int totalProducts;
  final List<Map<String, dynamic>> orders;
  final int totalOrders;

  factory AdminUserDetails.fromJson(Map<String, dynamic> json) {
    final profile = json['profile'];
    final productsPage = json['products'];
    final ordersPage = json['orders'];
    if (profile is! Map<String, dynamic> ||
        productsPage is! Map<String, dynamic> ||
        ordersPage is! Map<String, dynamic>) {
      throw const FormatException('Data detail pengguna tidak lengkap.');
    }

    final products = _detailPage(productsPage);
    final orders = _detailPage(ordersPage);
    return AdminUserDetails(
      profile: profile,
      businesses: _detailRows(json['businesses'], 'bisnis'),
      sellerApplications: _detailRows(
        json['seller_applications'],
        'pengajuan seller',
      ),
      products: products.items,
      totalProducts: products.total,
      orders: orders.items,
      totalOrders: orders.total,
    );
  }
}

({List<Map<String, dynamic>> items, int total}) _detailPage(
  Map<String, dynamic> json,
) {
  final items = _detailRows(json['items'], 'detail');
  final total = json['total'];
  if (total is! num || total < 0) {
    throw const FormatException('Jumlah data detail pengguna tidak valid.');
  }
  return (items: items, total: total.toInt());
}

List<Map<String, dynamic>> _detailRows(Object? value, String label) {
  if (value is! List<dynamic> ||
      !value.every((item) => item is Map<String, dynamic>)) {
    throw FormatException('Daftar $label pengguna tidak valid.');
  }
  return value.cast<Map<String, dynamic>>();
}
