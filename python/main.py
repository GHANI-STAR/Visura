from datetime import datetime
from typing import Any, Dict, List, Optional
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from .firebase_config import db
from fastapi.middleware.cors import CORSMiddleware
from werkzeug.security import check_password_hash, generate_password_hash

app = FastAPI(
    title="Library Face Scan Backend",
    description="Backend Python untuk integrasi Kios Presensi Wajah & Firestore",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ==========================================
# PYDANTIC MODELS UNTUK AUTH ADMIN
# ==========================================
class AdminRegisterRequest(BaseModel):
  username: str
  email: str
  nama: str
  password: str


class AdminLoginRequest(BaseModel):
  username: str  # Bisa diisi username atau email
  password: str


class ForgotPasswordRequest(BaseModel):
  email: str


class ResetPasswordRequest(BaseModel):
  email: str
  reset_code: str
  new_password: str


# ==========================================
# 4. ENDPOINT AUTENTIKASI ADMIN (LOGIN & LUPA PASSWORD)
# ==========================================


@app.post("/admin/register")
def register_admin(admin: AdminRegisterRequest):
  """Endpoint untuk membuat akun admin pertama kali (password otomatis di-hash)"""
  try:
    # Cek apakah username atau email sudah terpakai
    existing_user = (
        db.collection("admins").where("username", "==", admin.username).get()
    )
    existing_email = (
        db.collection("admins").where("email", "==", admin.email).get()
    )

    if len(existing_user) > 0 or len(existing_email) > 0:
      raise HTTPException(
          status_code=400, detail="Username atau Email sudah terdaftar"
      )

    doc_ref = db.collection("admins").document()
    doc_ref.set({
        "username": admin.username,
        "email": admin.email,
        "nama": admin.nama,
        "password": generate_password_hash(admin.password),  # Hash password
        "reset_code": None,
    })

    return {
        "status": "success",
        "id": doc_ref.id,
        "message": "Akun admin berhasil dibuat",
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/login")
def login_admin(login_data: AdminLoginRequest):
  """Endpoint Login Admin menggunakan Username atau Email"""
  try:
    # Cari berdasarkan username dulu
    docs = (
        db.collection("admins")
        .where("username", "==", login_data.username)
        .get()
    )

    # Jika tidak ketemu, cari berdasarkan email
    if len(docs) == 0:
      docs = (
          db.collection("admins")
          .where("email", "==", login_data.username)
          .get()
      )

    if len(docs) == 0:
      raise HTTPException(status_code=401, detail="Akun admin tidak ditemukan")

    admin_doc = docs[0]
    admin_dict = admin_doc.to_dict()

    # Verifikasi kecocokan password
    if not check_password_hash(admin_dict["password"], login_data.password):
      raise HTTPException(status_code=401, detail="Password salah")

    return {
        "status": "success",
        "message": "Login berhasil",
        "admin": {
            "id": admin_doc.id,
            "username": admin_dict["username"],
            "email": admin_dict["email"],
            "nama": admin_dict["nama"],
        },
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/forgot-password")
def forgot_password(req: ForgotPasswordRequest):
  """Tahap 1 Lupa Password: Cek email & buat kode reset 6 digit"""
  try:
    docs = db.collection("admins").where("email", "==", req.email).get()
    if len(docs) == 0:
      raise HTTPException(status_code=404, detail="Email tidak terdaftar")

    admin_doc = docs[0]
    # Generate kode OTP 6 digit
    kode_otp = str(random.randint(100000, 999999))

    # Simpan kode OTP ke dokumen admin di Firestore
    db.collection("admins").document(admin_doc.id).update(
        {"reset_code": kode_otp}
    )

    # Catatan: Di lingkungan produksi, kode_otp dikirim via SMTP/Email.
    # Untuk tahap development, kita kembalikan di response agar mudah diuji di Flutter.
    return {
        "status": "success",
        "message": "Kode verifikasi berhasil dibuat",
        "dev_otp": kode_otp,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/reset-password")
def reset_password(req: ResetPasswordRequest):
  """Tahap 2 Lupa Password: Verifikasi kode & simpan password baru"""
  try:
    docs = db.collection("admins").where("email", "==", req.email).get()
    if len(docs) == 0:
      raise HTTPException(status_code=404, detail="Email tidak ditemukan")

    admin_doc = docs[0]
    admin_dict = admin_doc.to_dict()

    if (
        not admin_dict.get("reset_code")
        or admin_dict.get("reset_code") != req.reset_code
    ):
      raise HTTPException(status_code=400, detail="Kode verifikasi salah")

    # Update password baru (di-hash) dan hapus reset_code
    db.collection("admins").document(admin_doc.id).update({
        "password": generate_password_hash(req.new_password),
        "reset_code": None,
    })

    return {
        "status": "success",
        "message": "Password berhasil diperbarui. Silakan login kembali.",
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))

# ==========================================
# PYDANTIC MODELS (Validasi Data Masuk)
# ==========================================
class BorrowedBook(BaseModel):
  kode: str
  judul: str
  tanggal: str


class MemberModel(BaseModel):
  nama: str
  npm: str
  prodi: str
  tanggal_lahir: str
  lunas: bool = True
  foto: Optional[str] = ""
  biometrik_terdaftar: bool = False
  borrowed_books: List[BorrowedBook] = []
  kekurangan_iuran: str = "0"
  tagihan: Optional[str] = "0"


class BookModel(BaseModel):
  judul: str
  kode: str
  penulis: str
  kategori: str
  tahun_terbit: str
  deskripsi: str
  cover: Optional[str] = ""


class FaceScanRequest(BaseModel):
  npm: str
  nama: str
  foto: Optional[str] = ""

# 1. ENDPOINT MANAJEMEN ANGGOTA (MEMBERS)
@app.get("/members", response_model=List[Dict[str, Any]])
def get_members():
  """Mengambil semua data anggota dari Firestore"""
  try:
    docs = db.collection("members").stream()
    result = []
    for doc in docs:
      data = doc.to_dict()
      data["id"] = doc.id
      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members")
def add_member(member: MemberModel):
  """Menambahkan anggota baru ke Firestore"""
  try:
    doc_ref = db.collection("members").document()
    member_data = member.dict()
    doc_ref.set(member_data)
    return {"status": "success", "id": doc_ref.id, "message": "Anggota berhasil ditambahkan"}
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.put("/members/{member_id}")
def update_member(member_id: str, member_data: dict):
  """Memperbarui data anggota"""
  try:
    doc_ref = db.collection("members").document(member_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")
    doc_ref.update(member_data)
    return {"status": "success", "message": "Anggota berhasil diperbarui"}
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.delete("/members/{member_id}")
def delete_member(member_id: str):
  """Menghapus anggota dari Firestore"""
  try:
    doc_ref = db.collection("members").document(member_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")
    doc_ref.delete()
    return {"status": "success", "message": "Anggota berhasil dihapus"}
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 2. ENDPOINT KATALOG BUKU (BOOKS)
# ==========================================


@app.get("/books", response_model=List[Dict[str, Any]])
def get_books():
  """Mengambil katalog buku dari Firestore"""
  try:
    docs = db.collection("books").stream()
    result = []
    for doc in docs:
      data = doc.to_dict()
      data["id"] = doc.id
      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/books")
def add_book(book: BookModel):
  """Menambahkan buku baru"""
  try:
    doc_ref = db.collection("books").document()
    book_data = book.dict()
    doc_ref.set(book_data)
    return {"status": "success", "id": doc_ref.id, "message": "Buku berhasil ditambahkan"}
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.put("/books/{book_id}")
def update_book(book_id: str, book_data: dict):
  """Memperbarui data buku"""
  try:
    doc_ref = db.collection("books").document(book_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Buku tidak ditemukan")
    doc_ref.update(book_data)
    return {"status": "success", "message": "Buku berhasil diperbarui"}
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.delete("/books/{book_id}")
def delete_book(book_id: str):
  """Menghapus buku"""
  try:
    doc_ref = db.collection("books").document(book_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Buku tidak ditemukan")
    doc_ref.delete()
    return {"status": "success", "message": "Buku berhasil dihapus"}
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))

# 3. ENDPOINT FACE SCAN & VISITOR LOG (STUB)

@app.post("/scan-face")
def scan_face_endpoint(scan: FaceScanRequest):
  """Endpoint simulasi deteksi wajah (nanti diisi algoritma OpenCV/Face Recognition).

  Mencatat presensi ke visitor_logs dan memperbarui statistik dashboard.
  """
  try:
    now = datetime.now()
    time_str = now.strftime("%H:%M")

    aksi = "Mengunjungi"

    new_log = {
        "aksi": aksi,
        "user": f"{scan.nama}_{scan.npm}",
        "nama": scan.nama,
        "npm": scan.npm,
        "foto": scan.foto or "",
        "waktu": time_str,
        "timestamp": firestore.SERVER_TIMESTAMP,
    }

    # Simpan ke collection 'visitor_logs'
    db.collection("visitor_logs").add(new_log)

    return {
        "status": "success",
        "message": f"Presensi berhasil dicatat untuk {scan.nama} ({scan.npm})",
        "aksi": aksi,
        "waktu": time_str,
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


if __name__ == "__main__":
  import uvicorn

  uvicorn.run("main:app", host="127.0.0.1", port=8000, reload=True)