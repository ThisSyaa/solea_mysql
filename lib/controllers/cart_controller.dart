import 'package:flutter/foundation.dart';

import 'auth_controller.dart';
import 'product_controller.dart';
import '../models/cart_item.dart';
import '../models/product.dart';
import '../services/api_client.dart';

/// Keranjang belanja. State lokal tetap sinkron dan cepat (UI tidak berubah);
/// perubahan disimpan ke tabel `cart_items` lewat REST API.
/// cart_items hanya menyimpan (user_id, product_size_id, quantity); produknya
/// ditentukan oleh product_sizes, jadi dikirim sebagai nama produk + ukuran.
class CartController extends ChangeNotifier {
  CartController._();

  static final CartController instance = CartController._();

  final List<CartItem> _items = [];

  String? _loadedUid;
  String? _lastError;

  bool _isLoading = false;
  bool _hasLoaded = false;
  bool _saveQueued = false;
  int _generation = 0;

  Future<void> _pendingWrite = Future<void>.value();

  List<CartItem> get items => List<CartItem>.unmodifiable(_items);

  int get totalItems =>
      _items.fold<int>(0, (total, item) => total + item.quantity);

  int get subtotal =>
      _items.fold<int>(0, (total, item) => total + item.subtotal);

  bool get isLoading => _isLoading;

  String? get lastError => _lastError;

  bool contains(Product product, int size) {
    return _items.any(
      (item) => item.product.name == product.name && item.size == size,
    );
  }

  // ---------------------------------------------------------------- load
  /// Nama method dipertahankan agar AuthGate tidak berubah.
  Future<void> loadFromFirebase({bool forceRefresh = false}) async {
    final user = AuthController.firebaseUser;

    if (user == null) {
      resetForSignedOut();
      return;
    }

    if (_isLoading) return;
    if (!forceRefresh && _hasLoaded && _loadedUid == user.uid) return;

    if (_loadedUid != user.uid) {
      _generation++;
      _items.clear();
      _hasLoaded = false;
    }

    _loadedUid = user.uid;
    final loadGeneration = _generation;

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final res = await ApiClient.dio.get('/cart');

      if (_generation != loadGeneration ||
          AuthController.currentUid != user.uid) {
        return;
      }

      final restored = <CartItem>[];
      for (final raw in (res.data as List)) {
        if (raw is! Map) continue;
        final name = raw['productName'];
        if (name is! String) continue;

        Product? matched;
        for (final p in ProductController.products) {
          if (p.name == name) {
            matched = p;
            break;
          }
        }
        if (matched == null) continue;

        final qty = _toInt(raw['quantity']);
        restored.add(CartItem(
          product: matched,
          size: _toInt(raw['size']),
          quantity: qty < 1 ? 1 : qty,
        ));
      }

      _items
        ..clear()
        ..addAll(restored);
      _hasLoaded = true;
    } catch (e) {
      if (_generation == loadGeneration) {
        _lastError = ApiClient.messageOf(e);
      }
    } finally {
      if (_generation == loadGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  // ------------------------------------------------------------ mutasi
  void add(Product product, int size, [int quantity = 1]) {
    if (quantity < 1 || !product.sizes.contains(size)) return;

    final index = _items.indexWhere(
      (item) => item.product.name == product.name && item.size == size,
    );

    if (index == -1) {
      _items.add(CartItem(product: product, size: size, quantity: quantity));
    } else {
      _items[index].quantity += quantity;
    }

    _changed();
  }

  void increment(CartItem item) {
    if (!_items.contains(item)) return;
    item.quantity++;
    _changed();
  }

  void decrement(CartItem item) {
    if (!_items.contains(item)) return;

    if (item.quantity <= 1) {
      _items.remove(item);
    } else {
      item.quantity--;
    }

    _changed();
  }

  void remove(CartItem item) {
    if (_items.remove(item)) _changed();
  }

  List<CartItem> snapshot() {
    return _items
        .map((i) => CartItem(product: i.product, size: i.size, quantity: i.quantity))
        .toList();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    _changed();
  }

  // ------------------------------------------------- simpan ke database
  void _changed() {
    notifyListeners();
    _scheduleSave();
  }

  void _scheduleSave() {
    final uid = _loadedUid;
    if (AuthController.currentUid == null || uid == null) return;
    if (_saveQueued) return; // perubahan berikutnya ikut terkirim sekalian

    _saveQueued = true;
    _pendingWrite = _pendingWrite.then((_) async {
      _saveQueued = false;
      await _push(uid);
    });
  }

  /// Menyamakan isi tabel cart_items milik pengguna dengan state lokal.
  Future<void> _push(String uid) async {
    if (AuthController.currentUid != uid) return;
    final generation = _generation;
    final lines = snapshot();

    try {
      await ApiClient.dio.delete('/cart');
      for (final line in lines) {
        if (_generation != generation) return;
        try {
          await ApiClient.dio.post('/cart', data: {
            'productName': line.product.name,
            'size': line.size,
            'quantity': line.quantity,
          });
        } catch (e) {
          // Contoh: 409 stok tidak cukup. Item lain tetap disimpan.
          _lastError = ApiClient.messageOf(e);
          notifyListeners();
        }
      }
    } catch (e) {
      _lastError = ApiClient.messageOf(e);
      notifyListeners();
    }
  }

  // --------------------------------------------------- logout / ganti akun
  void resetForSignedOut() {
    _generation++;
    _items.clear();
    _loadedUid = null;
    _lastError = null;
    _isLoading = false;
    _hasLoaded = false;
    _saveQueued = false;
    notifyListeners();
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
