int _int(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : (int.tryParse('$v') ?? fallback);

class AdminProduct {
  final String id; // products.id di MySQL (teks); kosong = produk baru
  final String name;
  final String category;
  final int price;

  /// Dari database = jumlah stok semua ukuran. Saat disimpan, bila nilainya
  /// diubah admin, angka itu dipakai sebagai stok SETIAP ukuran.
  final int stock;
  final String imageUrl;
  final String description;
  final List<int> sizes;
  final double rating;

  const AdminProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.stock,
    required this.imageUrl,
    required this.description,
    required this.sizes,
    this.rating = 0,
  });

  /// Dari JSON GET /api/products.
  factory AdminProduct.fromJson(Map<String, dynamic> d) {
    final stocks = d['sizeStock'];
    final total = stocks is List
        ? stocks.whereType<Map>().fold<int>(0, (s, e) => s + _int(e['stock']))
        : 0;
    final rawSizes = d['sizes'];
    return AdminProduct(
      id: '${d['id']}',
      name: d['name']?.toString() ?? '',
      category: d['category']?.toString() ?? '',
      price: _int(d['price']),
      stock: total,
      imageUrl: d['imageUrl']?.toString() ?? '',
      description: d['description']?.toString() ?? '',
      sizes: rawSizes is List
          ? rawSizes.whereType<num>().map((e) => e.toInt()).toList()
          : <int>[],
      rating: d['rating'] is num ? (d['rating'] as num).toDouble() : 0,
    );
  }
}

class AdminOrderItem {
  final String name;
  final String category;
  final String imageUrl;
  final int size;
  final int quantity;
  final int price;

  const AdminOrderItem({
    required this.name,
    required this.category,
    required this.imageUrl,
    required this.size,
    required this.quantity,
    required this.price,
  });

  int get subtotal => price * quantity;

  factory AdminOrderItem.fromJson(Map<String, dynamic> m) => AdminOrderItem(
        name: m['productName']?.toString() ?? '-',
        category: m['category']?.toString() ?? '',
        imageUrl: m['imageUrl']?.toString() ?? '',
        size: _int(m['size']),
        quantity: _int(m['quantity'], 1),
        price: _int(m['price']),
      );
}

class AdminOrder {
  final String id; // kode pesanan SL-xxxxx
  final String uid; // users.id pemilik pesanan
  final String customerName;
  final String phone;
  final String address;
  final String paymentMethod;
  final String status;
  final int total;
  final int shippingCost;
  final DateTime createdAt;
  final List<AdminOrderItem> items;

  const AdminOrder({
    required this.id,
    required this.uid,
    required this.customerName,
    required this.phone,
    required this.address,
    required this.paymentMethod,
    required this.status,
    required this.total,
    required this.shippingCost,
    required this.createdAt,
    required this.items,
  });

  factory AdminOrder.fromJson(Map<String, dynamic> d) {
    final items = <AdminOrderItem>[];
    final raw = d['items'];
    if (raw is List) {
      for (final r in raw) {
        if (r is Map) {
          items.add(AdminOrderItem.fromJson(Map<String, dynamic>.from(r)));
        }
      }
    }
    return AdminOrder(
      id: d['orderCode']?.toString() ?? '${d['id']}',
      uid: '${d['userId'] ?? ''}',
      customerName: d['customerName']?.toString() ?? '-',
      phone: d['phone']?.toString() ?? '-',
      address: d['address']?.toString() ?? '-',
      paymentMethod: d['paymentMethod']?.toString() ?? '-',
      status: d['status']?.toString() ?? 'Diproses',
      total: _int(d['total']),
      shippingCost: _int(d['shippingCost']),
      createdAt: DateTime.tryParse('${d['createdAt']}')?.toLocal() ??
          DateTime.now(),
      items: items,
    );
  }
}
