import 'package:flutter/foundation.dart';

import 'auth_controller.dart';
import 'product_controller.dart';
import '../models/product.dart';
import '../services/api_client.dart';

/// Wishlist pengguna, tersimpan di tabel `wishlists` lewat REST API.
class WishlistController extends ChangeNotifier {
  WishlistController._();

  static final WishlistController instance = WishlistController._();

  final Set<String> _names = <String>{};

  String? _loadedUid;
  String? _lastError;

  bool _isLoading = false;
  bool _hasLoaded = false;
  int _generation = 0;

  Future<void> _pendingWrite = Future<void>.value();

  bool contains(Product product) => _names.contains(product.name);

  int get count => _names.length;

  bool get isLoading => _isLoading;

  String? get lastError => _lastError;

  List<Product> get products => ProductController.products
      .where((product) => _names.contains(product.name))
      .toList(growable: false);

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
      _names.clear();
      _hasLoaded = false;
    }

    _loadedUid = user.uid;
    final loadGeneration = _generation;

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final res = await ApiClient.dio.get('/wishlist');

      if (_generation != loadGeneration ||
          AuthController.currentUid != user.uid) {
        return;
      }

      _names
        ..clear()
        ..addAll(
          (res.data as List)
              .whereType<Map>()
              .map((m) => m['productName'])
              .whereType<String>(),
        );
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

  /// Tampilan langsung berubah; penyimpanan ke database berjalan berurutan
  /// di belakang. Bila gagal, perubahan dibatalkan dan lastError diisi.
  void toggle(Product product) {
    final uid = _loadedUid;
    final name = product.name;
    final adding = !_names.contains(name);

    if (adding) {
      _names.add(name);
    } else {
      _names.remove(name);
    }
    notifyListeners();

    if (uid == null || AuthController.currentUid != uid) return;

    _pendingWrite = _pendingWrite.then((_) async {
      if (AuthController.currentUid != uid) return;
      try {
        if (adding) {
          await ApiClient.dio.post('/wishlist', data: {'productName': name});
        } else {
          await ApiClient.dio
              .delete('/wishlist', queryParameters: {'productName': name});
        }
      } catch (e) {
        if (adding) {
          _names.remove(name);
        } else {
          _names.add(name);
        }
        _lastError = ApiClient.messageOf(e);
        notifyListeners();
      }
    });
  }

  void resetForSignedOut() {
    _generation++;
    _names.clear();
    _loadedUid = null;
    _lastError = null;
    _isLoading = false;
    _hasLoaded = false;
    notifyListeners();
  }
}
