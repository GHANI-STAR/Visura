# Deploy Backend Visura ke Cloud (Render / Railway)

Agar **semua perangkat Android** (HP Admin dan Tablet Kios Presensi) terhubung ke database Cloud Firestore (`visura-7a764`) yang sama dari mana saja, deploy backend Python FastAPI (`python/main.py`) ke layanan cloud gratis seperti **Render** atau **Railway**.

> **Catatan Keamanan:** File `data/serviceAccountKey.json` sudah diabaikan oleh `.gitignore` dan `.dockerignore` agar kredensial privat Firebase tidak bocor ke repositori Git publik. Di server cloud, kredensial dimasukkan melalui Environment Variable.

---

## Opsi A — Deploy ke Render (Gratis, Rekomendasi)

1. **Push project ke GitHub** (pastikan `render.yaml`, `requirements.txt`, `Dockerfile`, dan folder `python/` ikut ter-push).
2. Buka [https://dashboard.render.com](https://dashboard.render.com) -> **New +** -> **Blueprint** (atau **Web Service** -> hubungkan repo GitHub ini).
   - Jika memilih **Web Service** manual:
     - **Runtime:** `Python 3`
     - **Build Command:** `pip install -r requirements.txt`
     - **Start Command:** `uvicorn python.main:app --host 0.0.0.0 --port $PORT`
     - **Health Check Path:** `/health`
3. Tambahkan **Environment Variables** pada service Render:
   - `APP_TIMEZONE_OFFSET_HOURS` = `7` *(WIB)*
   - `FIREBASE_SERVICE_ACCOUNT_JSON` = *(tempel seluruh isi file `data/serviceAccountKey.json` Anda dalam satu blok JSON)*
     - Alternatif jika menggunakan Render **Secret Files**: unggah ke `/etc/secrets/serviceAccountKey.json`, lalu isi `FIREBASE_CREDENTIALS_PATH` = `/etc/secrets/serviceAccountKey.json`.
4. Klik **Deploy**. Setelah status **Live**, catat URL publik Anda, misalnya:
   ```
   https://visura-api.onrender.com
   ```
5. Uji di browser dengan membuka `https://visura-api.onrender.com/health` — pastikan muncul `{"status":"ok","database":"firestore",...}`.

---

## Opsi B — Deploy ke Railway

   1. Buka [https://railway.app](https://railway.app) -> **New Project** -> **Deploy from GitHub repo**.
   2. Railway otomatis mendeteksi `Dockerfile` / `Procfile`.
   3. Di tab **Variables**, tambahkan:
      - `FIREBASE_SERVICE_ACCOUNT_JSON` = *(seluruh isi file `data/serviceAccountKey.json`)*
      - `APP_TIMEZONE_OFFSET_HOURS` = `7`
   4. Di tab **Settings** -> **Networking**, klik **Generate Domain** untuk mendapatkan URL `https://...up.railway.app`.

---

## Menghubungkan Semua Perangkat Android

Ada **2 cara** menghubungkan aplikasi Flutter Android ke backend cloud Anda:

### Cara 1: Langsung dari dalam aplikasi (Tanpa build ulang APK)
1. Buka aplikasi **Visura** di HP Admin maupun Tablet Kios.
2. Di halaman awal (*Pilih Mode Perangkat*) atau di pojok kanan atas **Dashboard Admin**, ketuk tombol **Server** (ikon awan).
3. Masukkan URL cloud Anda, misalnya:
   ```
   https://visura-api.onrender.com
   ```
4. Ketuk **Tes Koneksi** (paket gratis Render kadang butuh ~20–30 detik saat bangun pertama kali), lalu ketuk **Simpan**. URL akan tersimpan permanen di perangkat tersebut.

### Cara 2: Menanamkan URL permanen langsung ke APK Rilis
Saat membangun APK untuk dibagikan ke seluruh perangkat, sertakan flag `--dart-define`:

```bash
flutter build apk --release --dart-define=VISURA_API_URL=https://visura-api.onrender.com
```

Semua perangkat yang menginstal APK tersebut akan langsung terhubung ke server cloud secara otomatis.
