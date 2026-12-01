import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../services/api_client.dart';

/// Pengganti `User` milik Firebase. Hanya berisi field yang dipakai UI.
class SoleaUser {
  final String uid; // = users.id di MySQL (sebagai teks)
  final String? email;
  final String? displayName;
  final String username;
  final String role;

  const SoleaUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.username,
    required this.role,
  });

  /// Di versi MySQL verifikasi email hanya mengisi email_verified_at
  /// (tanpa mengirim email), jadi akun selalu dianggap terverifikasi.
  bool get emailVerified => true;

  factory SoleaUser.fromJson(Map<String, dynamic> j) => SoleaUser(
        uid: '${j['id']}',
        email: j['email'] as String?,
        displayName: j['name'] as String?,
        username: (j['username'] ?? '') as String,
        role: (j['role'] ?? 'customer') as String,
      );
}

/// Autentikasi lewat REST API (JWT) ke MySQL. Nama method publik sengaja
/// dibuat sama dengan versi Firebase agar halaman UI tidak berubah.
class AuthController {
  static SoleaUser? _user;
  static final StreamController<SoleaUser?> _changes =
      StreamController<SoleaUser?>.broadcast();

  static String? currentName;
  static String? currentUsername;
  static String? currentEmail;
  static bool isCurrentUserAdmin = false;

  static final ValueNotifier<Uint8List?> photoNotifier =
      ValueNotifier<Uint8List?>(null);

  /// Tidak ada pengiriman email di versi ini.
  static bool lastVerificationEmailSent = false;

  static SoleaUser? get firebaseUser => _user;
  static String? get currentUid => _user?.uid;

  static bool isVerified(SoleaUser user) => user.emailVerified;

  /// Seperti authStateChanges Firebase: langsung mengirim keadaan saat ini,
  /// lalu setiap perubahan login/logout.
  static Stream<SoleaUser?> get authStateChanges async* {
    yield _user;
    yield* _changes.stream;
  }

  static void _setUser(SoleaUser? user) {
    _user = user;
    if (user == null) {
      currentName = null;
      currentUsername = null;
      currentEmail = null;
      isCurrentUserAdmin = false;
      photoNotifier.value = null;
    } else {
      currentName = user.displayName;
      currentUsername = user.username;
      currentEmail = user.email;
      isCurrentUserAdmin = user.role.toLowerCase() == 'admin';
    }
    _changes.add(user);
  }

  /// Dipanggil sekali di main(): memulihkan sesi dari token tersimpan.
  static Future<bool> restoreSession() async {
    await ApiClient.loadToken();
    if (!ApiClient.hasToken) return false;
    try {
      final res = await ApiClient.dio.get('/auth/me');
      _user = SoleaUser.fromJson(
        Map<String, dynamic>.from((res.data as Map)['user'] as Map),
      );
      _applyFromUser();
      return true;
    } on DioException catch (e) {
      // Token kedaluwarsa/tidak valid -> bersihkan. Server mati -> tetap
      // anggap belum login supaya aplikasi tidak macet di layar loading.
      if (e.response?.statusCode == 401) await ApiClient.clearToken();
      _user = null;
      return false;
    } catch (_) {
      _user = null;
      return false;
    }
  }

  static void _applyFromUser() {
    final u = _user;
    if (u == null) return;
    currentName = u.displayName;
    currentUsername = u.username;
    currentEmail = u.email;
    isCurrentUserAdmin = u.role.toLowerCase() == 'admin';
  }

  // ------------------------------------------------------------- register
  /// Mengembalikan null bila berhasil, atau pesan error.
  static Future<String?> registerWithFirebase({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    lastVerificationEmailSent = false;

    final cleanName = name.trim();
    final cleanUsername = username.trim();
    final cleanEmail = email.trim();

    if (cleanName.length < 3) return 'Nama minimal 3 karakter.';
    if (!RegExp(r'^[a-zA-Z0-9._]{3,20}$').hasMatch(cleanUsername)) {
      return 'Username harus 3–20 karakter dan hanya boleh berisi huruf, '
          'angka, titik, atau underscore.';
    }
    if (!RegExp(r'^[\w.\-+]+@([\w-]+\.)+[a-zA-Z]{2,}$').hasMatch(cleanEmail)) {
      return 'Format email tidak valid.';
    }
    if (password.length < 6) return 'Password minimal 6 karakter.';

    try {
      // Backend langsung mengembalikan token, tetapi alur UI lama kembali ke
      // halaman login setelah daftar, jadi token tidak disimpan di sini.
      await ApiClient.dio.post('/auth/register', data: {
        'name': cleanName,
        'username': cleanUsername,
        'email': cleanEmail,
        'password': password,
      });
      return null;
    } catch (e) {
      return ApiClient.messageOf(e);
    }
  }

  // ---------------------------------------------------------------- login
  /// `email` boleh berisi email atau username (backend menerima keduanya).
  static Future<String?> loginWithFirebase({
    required String email,
    required String password,
  }) async {
    try {
      final res = await ApiClient.dio.post('/auth/login', data: {
        'identifier': email.trim(),
        'password': password,
      });
      final body = Map<String, dynamic>.from(res.data as Map);
      await ApiClient.saveToken(body['token'] as String);
      _setUser(SoleaUser.fromJson(
        Map<String, dynamic>.from(body['user'] as Map),
      ));
      return null;
    } catch (e) {
      return ApiClient.messageOf(e);
    }
  }

  static Future<String?> signInWithGoogle() async =>
      'Login Google tidak tersedia pada versi MySQL.';

  // -------------------------------------------------------------- profil
  static Future<void> loadFirebaseProfile() async {
    final res = await ApiClient.dio.get('/auth/me');
    final user = SoleaUser.fromJson(
      Map<String, dynamic>.from((res.data as Map)['user'] as Map),
    );
    _user = user;
    _applyFromUser();
  }

  static Future<String?> updateFirebaseProfile({required String name}) async {
    final cleanName = name.trim();
    if (cleanName.length < 3) return 'Nama minimal 3 karakter.';
    if (_user == null) return 'Sesi login tidak ditemukan. Silakan login kembali.';
    try {
      final res = await ApiClient.dio.patch('/auth/profile', data: {
        'name': cleanName,
      });
      _user = SoleaUser.fromJson(
        Map<String, dynamic>.from((res.data as Map)['user'] as Map),
      );
      _applyFromUser();
      return null;
    } catch (e) {
      return ApiClient.messageOf(e);
    }
  }

  /// Skema 10 tabel tidak punya kolom foto profil.
  static Future<String?> updateProfilePhoto(Uint8List? bytes) async =>
      'Foto profil tidak tersedia pada versi MySQL.';

  // -------------------------------------------------------------- alamat
  /// Mengembalikan alamat utama pengguna (atau null bila belum ada).
  static Future<Map<String, String>?> loadFirebaseAddress() async {
    if (_user == null) throw StateError('Silakan login kembali.');
    final res = await ApiClient.dio.get('/addresses');
    final list = (res.data as List).cast<Map>();
    if (list.isEmpty) return null;
    final a = list.firstWhere(
      (x) => x['isPrimary'] == true,
      orElse: () => list.first,
    );
    return {
      'name': '${a['recipientName'] ?? ''}',
      'phone': '${a['phone'] ?? ''}',
      'address': '${a['address'] ?? ''}',
    };
  }

  static Future<String?> saveFirebaseAddress({
    required String name,
    required String phone,
    required String address,
  }) async {
    if (_user == null) return 'Sesi login tidak ditemukan. Silakan login kembali.';
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    final cleanAddress = address.trim();
    if (cleanName.length < 3) return 'Nama penerima minimal 3 karakter.';
    if (cleanPhone.length < 8) return 'Nomor HP minimal 8 karakter.';
    if (cleanAddress.length < 10) return 'Alamat lengkap minimal 10 karakter.';

    final payload = {
      'recipientName': cleanName,
      'phone': cleanPhone,
      'address': cleanAddress,
      'isPrimary': true,
    };
    try {
      final res = await ApiClient.dio.get('/addresses');
      final list = (res.data as List).cast<Map>();
      if (list.isEmpty) {
        await ApiClient.dio.post('/addresses', data: payload);
      } else {
        final a = list.firstWhere(
          (x) => x['isPrimary'] == true,
          orElse: () => list.first,
        );
        await ApiClient.dio.put('/addresses/${a['id']}', data: payload);
      }
      return null;
    } catch (e) {
      return ApiClient.messageOf(e);
    }
  }

  // ------------------------------------------------------------- password
  static Future<String?> sendFirebasePasswordResetEmail(String email) async =>
      'Reset password lewat email belum tersedia pada versi MySQL.';

  static Future<String?> changeFirebasePassword({
    required String oldPassword,
    required String newPassword,
  }) async =>
      'Ganti password belum tersedia pada versi MySQL.';

  // --------------------------------------------------------------- logout
  static Future<void> logoutFromFirebase() async {
    await ApiClient.clearToken();
    _setUser(null);
  }

  static Future<void> logout() => logoutFromFirebase();
}
