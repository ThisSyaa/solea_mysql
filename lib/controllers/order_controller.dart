import 'package:flutter/foundation.dart';

import 'auth_controller.dart';
import 'product_controller.dart';
import '../models/cart_item.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../services/api_client.dart';

/// Riwayat pesanan dan checkout lewat REST API.
/// Checkout berjalan sebagai satu transaksi di server (tabel orders +
/// order_items, stok product_sizes berkurang, ROLLBACK bila stok kurang).
/// Total dihitung server, bukan dari angka kiriman klien.
class OrderController extends ChangeNotifier {
  OrderController._();

  static final OrderController instance = OrderController._();

  final List<Order> _orders = [];

  String? _loadedUid;
  String? _lastError;

  bool _isLoading = false;
  bool _hasLoaded = false;

  List<Order> get orders {
    if (_loadedUid == null || _loadedUid != AuthController.currentUid) {
      return const <Order>[];
    }
    return List<Order>.unmodifiable(_orders);
  }

  bool get isLoading => _isLoading;

  String? get lastError => _lastError;

  // ---------------------------------------------------------------- load
  Future<void> loadOrders({bool forceRefresh = false}) async {
    final user = AuthController.firebaseUser;

    if (user == null) {
      _orders.clear();
      _loadedUid = null;
      _hasLoaded = false;
      _isLoading = false;
      _lastError = 'Silakan login untuk melihat pesanan.';
      notifyListeners();
      return;
    }

    if (_isLoading) return;
    if (!forceRefresh && _hasLoaded && _loadedUid == user.uid) return;

    if (_loadedUid != user.uid) _orders.clear();

    _loadedUid = user.uid;
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final res = await ApiClient.dio.get('/orders');

      // Hindari menampilkan data akun lama ketika sesi berubah.
      if (AuthController.currentUid != user.uid) {
        _orders.clear();
        _loadedUid = null;
        _hasLoaded = false;
        return;
      }

      final loaded = (res.data as List)
          .whereType<Map>()
          .map((m) => orderFromJson(Map<String, dynamic>.from(m)))
          .toList();

      _orders
        ..clear()
        ..addAll(loaded);
      _hasLoaded = true;
      _lastError = null;
    } catch (e) {
      _hasLoaded = false;
      _lastError = ApiClient.messageOf(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------ checkout
  /// Mengembalikan null bila berhasil, atau pesan error.
  Future<String?> createOrder({
    required List<CartItem> items,
    required int shippingCost,
    required String customerName,
    required String phone,
    required String address,
    required String paymentMethod,
  }) async {
    final user = AuthController.firebaseUser;

    if (user == null) {
      return 'Sesi login tidak ditemukan. Silakan login kembali.';
    }
    if (items.isEmpty) return 'Keranjang kamu masih kosong.';
    if (items.length > 30) {
      return 'Jumlah jenis produk dalam pesanan terlalu banyak.';
    }

    final cleanName = customerName.trim();
    final cleanPhone = phone.trim();
    final cleanAddress = address.trim();

    if (cleanName.length < 3) return 'Nama penerima minimal 3 karakter.';

    final phoneDigits = cleanPhone.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.length < 8) return 'Nomor HP belum valid.';

    if (cleanAddress.length < 10) {
      return 'Alamat lengkap minimal 10 karakter.';
    }
    if (shippingCost < 0) return 'Biaya pengiriman tidak valid.';
    if (!['Transfer Bank', 'E-Wallet'].contains(paymentMethod)) {
      return 'Metode pembayaran tidak valid.';
    }
    for (final item in items) {
      if (item.quantity < 1 || item.size < 1) {
        return 'Data produk dalam keranjang tidak valid.';
      }
    }

    try {
      final res = await ApiClient.dio.post('/orders', data: {
        'recipientName': cleanName,
        'phone': cleanPhone,
        'address': cleanAddress,
        'paymentMethod': paymentMethod,
        'shippingCost': shippingCost,
        'items': items
            .map((i) => {
                  'productName': i.product.name,
                  'size': i.size,
                  'quantity': i.quantity,
                })
            .toList(),
      });

      final order = orderFromJson(Map<String, dynamic>.from(res.data as Map));

      if (AuthController.currentUid == user.uid) {
        if (_loadedUid != user.uid) {
          _orders.clear();
          _loadedUid = user.uid;
        }
        _orders.removeWhere((o) => o.id == order.id);
        _orders.insert(0, order);
        _hasLoaded = true;
        _lastError = null;
        notifyListeners();
      }
      return null;
    } catch (e) {
      return ApiClient.messageOf(e);
    }
  }

  // ------------------------------------------------- JSON -> model Order
  static Order orderFromJson(Map<String, dynamic> d) {
    final items = <CartItem>[];

    for (final raw in (d['items'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final name = raw['productName']?.toString() ?? '';
      final size = _toInt(raw['size'], fallback: 39);
      final qty = _toInt(raw['quantity'], fallback: 1);
      if (qty < 1) continue;

      // Pakai data katalog bila ada (rating, deskripsi), tapi harga yang
      // dipakai selalu snapshot harga saat pesanan dibuat.
      Product? catalog;
      for (final p in ProductController.products) {
        if (p.name == name) {
          catalog = p;
          break;
        }
      }

      items.add(CartItem(
        product: Product(
          name: name,
          category: raw['category']?.toString() ?? catalog?.category ?? '',
          price: _toInt(raw['price']),
          imageUrl: raw['imageUrl']?.toString() ?? catalog?.imageUrl ?? '',
          rating: catalog?.rating ?? 0,
          description: catalog?.description ??
              'Sepatu nyaman dengan desain modern untuk menemani aktivitas sehari-hari.',
          sizes: [size],
        ),
        size: size,
        quantity: qty,
      ));
    }

    final created = DateTime.tryParse('${d['createdAt']}')?.toLocal();

    return Order(
      id: d['orderCode']?.toString() ?? '${d['id']}',
      createdAt: created ?? DateTime.now(),
      items: items,
      shippingCost: _toInt(d['shippingCost']),
      total: _toInt(d['total']),
      customerName: d['customerName']?.toString() ?? '',
      phone: d['phone']?.toString() ?? '',
      address: d['address']?.toString() ?? '',
      paymentMethod: d['paymentMethod']?.toString() ?? '',
      status: d['status']?.toString() ?? 'Diproses',
    );
  }

  static int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }
}
