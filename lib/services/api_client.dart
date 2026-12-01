import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Klien HTTP tunggal untuk REST API SOLEA (Node.js + MySQL) di Vercel.
/// Alamat bisa diganti saat menjalankan (mis. untuk tes backend lokal):
///   flutter run -d chrome --dart-define=API_BASE=http://localhost:3000/api
class ApiClient {
  ApiClient._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'https://solea-backend.vercel.app/api',
  );

  static const String _tokenKey = 'solea_token';
  static String? _token;

  static final Dio dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      // Dinaikkan karena Vercel (serverless) bisa lambat saat cold start.
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      contentType: 'application/json',
    ),
  )..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final t = _token;
          if (t != null && t.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $t';
          }
          handler.next(options);
        },
      ),
    );

  static bool get hasToken => _token != null && _token!.isNotEmpty;

  static Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  static Future<void> saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  static Future<void> clearToken() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  /// Mengubah error Dio menjadi pesan yang aman ditampilkan ke pengguna.
  static String messageOf(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        return data['error'] as String;
      }
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
          return 'Server SOLEA tidak dapat dihubungi. Periksa koneksi '
              'internet kamu lalu coba lagi.';
        default:
          return 'Permintaan gagal (${error.response?.statusCode ?? 'tanpa status'}).';
      }
    }
    return 'Terjadi kesalahan. Coba lagi.';
  }
}