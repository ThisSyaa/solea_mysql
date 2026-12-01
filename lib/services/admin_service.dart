import 'dart:async';

import '../controllers/auth_controller.dart';
import '../controllers/product_controller.dart';
import '../models/admin_models.dart';
import 'api_client.dart';

/// Panel admin lewat REST API (endpoint /api/admin/*, butuh role 'admin').
class AdminService {
  AdminService._();

  /// Admin = kolom users.role = 'admin' (dibaca saat login dari /auth/me).
  static Future<bool> isAdmin() async => AuthController.isCurrentUserAdmin;

  /// Pengganti stream realtime Firestore: mengambil ulang tiap beberapa detik.
  /// Kegagalan pertama diteruskan ke UI; kegagalan berikutnya diabaikan
  /// supaya data terakhir tetap tampil.
  static Stream<T> _poll<T>(Future<T> Function() fetch) async* {
    var first = true;
    while (true) {
      try {
        yield await fetch();
      } catch (e) {
        if (first) throw Exception(ApiClient.messageOf(e));
      }
      first = false;
      await Future<void>.delayed(const Duration(seconds: 4));
    }
  }

  // ---------- PESANAN ----------
  static Stream<List<AdminOrder>> ordersStream() => _poll(() async {
        final res = await ApiClient.dio.get('/admin/orders');
        return (res.data as List)
            .whereType<Map>()
            .map((m) => AdminOrder.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      });

  /// Status valid: Diproses, Dikirim, Selesai, Dibatalkan. Membatalkan
  /// pesanan mengembalikan stok (dalam satu transaksi di server).
  static Future<void> updateOrderStatus(AdminOrder order, String status) async {
    try {
      await ApiClient.dio.patch(
        '/admin/orders/${Uri.encodeComponent(order.id)}/status',
        data: {'status': status},
      );
    } catch (e) {
      throw Exception(ApiClient.messageOf(e));
    }
  }

  // ---------- PRODUK ----------
  static Stream<List<AdminProduct>> productsStream() => _poll(() async {
        final res = await ApiClient.dio.get('/products');
        final list = (res.data as List)
            .whereType<Map>()
            .map((m) => AdminProduct.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        list.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        return list;
      });

  static Future<void> saveProduct(AdminProduct p) async {
    final body = {
      'name': p.name,
      'category': p.category,
      'price': p.price,
      'rating': p.rating,
      'description': p.description,
      'imageUrl': p.imageUrl,
      'sizes': p.sizes,
      'stock': p.stock,
    };
    try {
      if (p.id.isEmpty) {
        await ApiClient.dio.post('/admin/products', data: body);
      } else {
        await ApiClient.dio.put('/admin/products/${p.id}', data: body);

        // Stok hanya diubah bila admin mengganti angkanya.
        final res = await ApiClient.dio.get('/products/${p.id}');
        final current = AdminProduct.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
        if (current.stock != p.stock) {
          final sizes = current.sizes.isEmpty ? p.sizes : current.sizes;
          for (final size in sizes) {
            await ApiClient.dio.patch(
              '/admin/products/${p.id}/stock',
              data: {'size': size, 'stock': p.stock},
            );
          }
        }
      }
    } catch (e) {
      throw Exception(ApiClient.messageOf(e));
    }
    _refreshStore();
  }

  static Future<void> deleteProduct(String id) async {
    try {
      await ApiClient.dio.delete('/admin/products/$id');
    } catch (e) {
      throw Exception(ApiClient.messageOf(e));
    }
    _refreshStore();
  }

  /// Dulu mengisi koleksi Firestore dari katalog lokal. Di versi MySQL katalog
  /// sudah ada di database (seed), jadi tombolnya hanya memuat ulang katalog.
  static Future<int> importStoreCatalog(List<dynamic> _) async {
    await ProductController.load();
    return ProductController.products.length;
  }

  /// Muat ulang katalog toko agar perubahan admin langsung terlihat.
  static void _refreshStore() {
    unawaited(ProductController.load());
  }
}
