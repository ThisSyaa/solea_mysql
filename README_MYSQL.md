# SOLEA (versi MySQL) - klon Flutter untuk tugas Basis Data

Klon dari proyek SOLEA asli (Firebase) yang data dan loginnya dialihkan ke:

    Flutter (Dio + JWT)  ->  REST API Node.js (localhost:3000)  ->  MySQL db_solea (10 tabel)

Proyek asli (Firebase) untuk PBP TIDAK diubah; ini folder terpisah.

## Menjalankan
1. Nyalakan MySQL dan pastikan db_solea sudah terisi (db_solea/01..03.sql).
2. Backend: `cd solea_backend`, isi `.env` (DB_PASSWORD, JWT_SECRET), lalu `npm start`.
   Cek http://localhost:3000/api/health -> connected.
3. Flutter (target web/Chrome):

       flutter pub get
       flutter run -d chrome

   Alamat API lain: `flutter run -d chrome --dart-define=API_BASE=http://alamat:3000/api`

Akun uji (password: password123): admin@solea.test (admin), budi@solea.test,
siti@solea.test, rizky@solea.test, dewi@solea.test. Username juga diterima.

## Pemetaan fitur -> tabel
| Fitur UI | Endpoint | Tabel |
|---|---|---|
| Daftar / Login / Profil | /auth/register, /auth/login, /auth/me, /auth/profile | users |
| Alamat | /addresses | user_addresses |
| Katalog | /products | categories, products, product_sizes, product_images |
| Wishlist | /wishlist | wishlists |
| Keranjang | /cart | cart_items (-> product_sizes) |
| Checkout dan Pesanan Saya | /orders | orders, order_items (transaksi, stok berkurang) |
| Panel admin | /admin/orders, /admin/products | orders, products, product_sizes |

## Yang dihapus / berbeda dari versi Firebase
- Login Google, foto profil, reset dan ganti password, dan pengiriman email
  verifikasi (di sini email_verified_at langsung terisi).
- Chat, komunitas, bot AI, ulasan produk, dan pesan kontak (tidak ada di
  skema 10 tabel). Halaman /chat hanya menampilkan pemberitahuan.
- Panel admin memperbarui data tiap 4 detik (bukan realtime). Kolom "Stok"
  di form admin: bila angkanya diubah, nilai itu dipakai untuk SETIAP ukuran.
- Bila backend mati, katalog memakai cadangan assets/data/products.json
  (bukan dari MySQL). ProductController.loadedFromMySql menunjukkan sumbernya.

## Status pengujian
- Database dan backend: 46 uji otomatis (npm test) lulus di MySQL 8.0.46.
- Kode Flutter ini BELUM PERNAH DIKOMPILASI atau dijalankan oleh penulisnya
  (tanpa Flutter SDK). Hanya diperiksa: keseimbangan kurung, semua import
  relatif ada, dan setiap method yang dipakai UI ada di controller baru.
  Kemungkinan masih ada error compile; kirim pesan `flutter run` untuk diperbaiki.
