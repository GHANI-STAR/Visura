from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
import os
import random
import smtplib
from typing import Any, Dict, List, Optional
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from firebase_admin import firestore
from pydantic import BaseModel
from werkzeug.security import check_password_hash, generate_password_hash
from .firebase_config import db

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
# KONFIGURASI SISTEM
# ==========================================
DURASI_SEMESTER_HARI = 180
DEFAULT_DURASI_PINJAM_HARI = 7
APP_TZ_OFFSET = int(os.getenv("APP_TIMEZONE_OFFSET_HOURS", "7"))
APP_TZ = timezone(timedelta(hours=APP_TZ_OFFSET))


def now_local() -> datetime:
  return datetime.now(APP_TZ).replace(tzinfo=None)


@app.get("/")
def root_health():
  return {"status": "ok", "service": "Visura Library API", "version": "1.0.0"}


@app.get("/health")
def health_check():
  if db is None:
    raise HTTPException(status_code=503, detail="Firestore belum siap")
  return {
      "status": "ok",
      "database": "firestore",
      "timestamp": now_local().isoformat(timespec="seconds"),
  }

# Konfigurasi SMTP Email (Isi dengan email & App Password Gmail jika ingin kirim OTP via email)
SMTP_EMAIL = os.getenv("SMTP_EMAIL", "")
SMTP_PASSWORD = os.getenv("SMTP_PASSWORD", "")


# ==========================================
# PYDANTIC MODELS
# ==========================================
class BorrowedBook(BaseModel):
  kode: str
  judul: str
  borrowed_at: str
  due_at: str


class BorrowBookRequest(BaseModel):
  kode: str
  judul: str
  due_at: Optional[str] = None


class MemberModel(BaseModel):
  nama: str
  npm: str
  prodi: str
  tanggal_lahir: str
  lunas: bool = True
  nominal_bayar: int = 0
  foto: Optional[str] = ""
  biometrik_terdaftar: bool = False
  face_embedding: Optional[List[float]] = None
  embedding: Optional[List[float]] = None
  embeddings: Optional[List[List[float]]] = None
  kekurangan_iuran: Optional[str] = "0"
  tagihan: Optional[str] = "2.000,00"
  borrowed_books: List[BorrowedBook] = []
  tanggal_berakhir_langganan: Optional[str] = None


class RenewSubscriptionRequest(BaseModel):
  nominal_bayar: int = 0
  metode_pembayaran: Optional[str] = ""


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


class AdminRegisterRequest(BaseModel):
  username: str
  email: str
  nama: str
  password: str


class AdminLoginRequest(BaseModel):
  username: str
  password: str


class ForgotPasswordRequest(BaseModel):
  email: str


class ResetPasswordRequest(BaseModel):
  email: str
  reset_code: str
  new_password: str


# ==========================================
# HELPER FUNCTIONS
# ==========================================
def kirim_email_otp(email_tujuan: str, kode_otp: str):
  """Mengirim kode OTP ke email admin via SMTP Gmail."""
  if not SMTP_EMAIL or not SMTP_PASSWORD:
    print(f"[INFO SMTP BELUM DIATUR] OTP untuk {email_tujuan}: {kode_otp}")
    return

  msg = EmailMessage()
  msg["Subject"] = "Kode Reset Password Admin - Visura Library"
  msg["From"] = SMTP_EMAIL
  msg["To"] = email_tujuan
  msg.set_content(
      f"Halo Admin,\n\nKode verifikasi reset password Anda adalah: {kode_otp}\n"
      "Jangan bagikan kode ini kepada siapa pun."
  )

  with smtplib.SMTP_SSL("smtp.gmail.com", 465) as smtp:
    smtp.login(SMTP_EMAIL, SMTP_PASSWORD)
    smtp.send_message(msg)


def _encode_member_for_firestore(data: dict) -> dict:
  """Menghindari nested array di Firestore dan menjaga konsistensi field biometrik."""
  payload = dict(data)
  if "embeddings" in payload:
    raw_embs = payload.pop("embeddings")
    if isinstance(raw_embs, list):
      encoded_angles = [
          {"v": [float(x) for x in vec]}
          for vec in raw_embs
          if isinstance(vec, list)
      ]
      if encoded_angles:
        payload["embeddings_angles"] = encoded_angles

  if payload.get("face_embedding") is None:
    payload.pop("face_embedding", None)
  if payload.get("embedding") is None:
    payload.pop("embedding", None)

  if "face_embedding" not in payload and isinstance(
      payload.get("embedding"), list
  ):
    payload["face_embedding"] = payload["embedding"]
  elif "embedding" not in payload and isinstance(
      payload.get("face_embedding"), list
  ):
    payload["embedding"] = payload["face_embedding"]

  return payload


def _decode_member_from_firestore(data: dict) -> dict:
  """Mengembalikan format embeddings multi-sudut dari Firestore ke klien Flutter."""
  angles = data.pop("embeddings_angles", None)
  if isinstance(angles, list) and "embeddings" not in data:
    data["embeddings"] = [
        item["v"]
        for item in angles
        if isinstance(item, dict) and isinstance(item.get("v"), list)
    ]

  if (
      "face_embedding" in data
      and isinstance(data["face_embedding"], list)
      and "embedding" not in data
  ):
    data["embedding"] = data["face_embedding"]
  elif (
      "embedding" in data
      and isinstance(data["embedding"], list)
      and "face_embedding" not in data
  ):
    data["face_embedding"] = data["embedding"]

  return data


def cek_dan_update_status_langganan(doc_id: str, data: dict) -> dict:
  """Mengecek apakah masa langganan 1 semester (180 hari) sudah lewat tenggat."""
  tgl_berakhir_str = data.get("tanggal_berakhir_langganan")
  if tgl_berakhir_str:
    try:
      tgl_berakhir = datetime.strptime(tgl_berakhir_str, "%Y-%m-%d").date()
      if now_local().date() > tgl_berakhir and data.get("lunas", True):
        data["lunas"] = False
        data["kekurangan_iuran"] = "2.000,00"
        db.collection("members").document(doc_id).update({
            "lunas": False,
            "kekurangan_iuran": "2.000,00",
        })
    except ValueError:
      pass
  return data


def format_durasi(delta: timedelta) -> str:
  """Mengubah selisih waktu menjadi teks hari, jam, atau menit."""
  total_detik = int(delta.total_seconds())
  hari = total_detik // 86400
  jam = (total_detik % 86400) // 3600
  menit = (total_detik % 3600) // 60

  if hari > 0:
    return f"{hari} hari {jam} jam" if jam > 0 else f"{hari} hari"
  elif jam > 0:
    return f"{jam} jam {menit} mnt" if menit > 0 else f"{jam} jam"
  else:
    return f"{max(1, menit)} mnt"


def check_due_status(book_data: dict) -> Dict[str, Any]:
  """Mengecek apakah waktu sekarang sudah melewati tanggal & jam due_at."""
  due_at_str = book_data.get("due_at")
  borrowed_at_str = book_data.get("borrowed_at")

  try:
    if due_at_str:
      batas_kembali = datetime.fromisoformat(due_at_str.replace("Z", ""))
    elif borrowed_at_str:
      borrowed_at = datetime.fromisoformat(borrowed_at_str.replace("Z", ""))
      batas_kembali = borrowed_at + timedelta(days=DEFAULT_DURASI_PINJAM_HARI)
    else:
      return {"isOverdue": False, "text": "-", "due_at": None}

    sekarang = now_local()

    if sekarang > batas_kembali:
      selisih = sekarang - batas_kembali
      return {
          "isOverdue": True,
          "text": f"Terlambat ({format_durasi(selisih)})",
          "due_at": batas_kembali.isoformat(timespec="seconds"),
      }
    else:
      sisa = batas_kembali - sekarang
      return {
          "isOverdue": False,
          "text": f"Sisa {format_durasi(sisa)}",
          "due_at": batas_kembali.isoformat(timespec="seconds"),
      }
  except Exception:
    return {"isOverdue": False, "text": "-", "due_at": due_at_str}


# ==========================================
# 1. ENDPOINT AUTENTIKASI ADMIN
# ==========================================
@app.post("/admin/register")
def register_admin(admin: AdminRegisterRequest):
  try:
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
        "password": generate_password_hash(admin.password),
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
  try:
    docs = (
        db.collection("admins")
        .where("username", "==", login_data.username)
        .get()
    )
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
  try:
    docs = db.collection("admins").where("email", "==", req.email).get()
    if len(docs) == 0:
      raise HTTPException(status_code=404, detail="Email tidak terdaftar")

    admin_doc = docs[0]
    kode_otp = str(random.randint(100000, 999999))
    db.collection("admins").document(admin_doc.id).update(
        {"reset_code": kode_otp}
    )

    kirim_email_otp(req.email, kode_otp)

    return {
        "status": "success",
        "message": "Kode verifikasi telah dikirim ke email Anda",
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/reset-password")
def reset_password(req: ResetPasswordRequest):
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
# 2. ENDPOINT MANAJEMEN ANGGOTA & LANGGANAN
# ==========================================
@app.get("/members", response_model=List[Dict[str, Any]])
def get_members():
  try:
    docs = db.collection("members").stream()
    result = []
    for doc in docs:
      data = _decode_member_from_firestore(doc.to_dict() or {})
      data["id"] = doc.id
      data = cek_dan_update_status_langganan(doc.id, data)

      evaluated_books = []
      for b in data.get("borrowed_books", []):
        due_info = check_due_status(b)
        b_copy = dict(b)
        b_copy["due_at"] = due_info["due_at"]
        b_copy["isOverdue"] = due_info["isOverdue"]
        b_copy["status_tenggat"] = due_info["text"]
        evaluated_books.append(b_copy)
      data["borrowed_books"] = evaluated_books

      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members")
def add_member(member: MemberModel):
  try:
    hari_ini = now_local().date()
    tgl_berakhir = hari_ini + timedelta(days=DURASI_SEMESTER_HARI)

    doc_ref = db.collection("members").document()
    member_data = _encode_member_for_firestore(member.model_dump())
    member_data["lunas"] = True
    member_data["kekurangan_iuran"] = "0"
    member_data["tanggal_berakhir_langganan"] = tgl_berakhir.strftime(
        "%Y-%m-%d"
    )

    doc_ref.set(member_data)
    return {
        "status": "success",
        "id": doc_ref.id,
        "message": (
            "Anggota berhasil ditambahkan (Lunas, aktif s/d"
            f" {member_data['tanggal_berakhir_langganan']})"
        ),
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members/{member_id}/renew")
def renew_member_subscription(member_id: str, req: RenewSubscriptionRequest):
  try:
    doc_ref = db.collection("members").document(member_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")

    hari_ini = now_local().date()
    tgl_berakhir_baru = hari_ini + timedelta(days=DURASI_SEMESTER_HARI)

    update_payload = {
        "lunas": True,
        "kekurangan_iuran": "0",
        "nominal_bayar": req.nominal_bayar,
        "tanggal_berakhir_langganan": tgl_berakhir_baru.strftime("%Y-%m-%d"),
    }
    if req.metode_pembayaran:
      update_payload["metode_pembayaran"] = req.metode_pembayaran

    doc_ref.update(update_payload)
    return {
        "status": "success",
        "message": (
            "Langganan diperpanjang (Lunas s/d"
            f" {tgl_berakhir_baru.strftime('%Y-%m-%d')})"
        ),
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members/reset-semester")
def reset_all_semester_subscriptions():
  try:
    docs = db.collection("members").stream()
    count = 0
    for doc in docs:
      db.collection("members").document(doc.id).update({
          "lunas": False,
          "kekurangan_iuran": "2.000,00",
      })
      count += 1
    return {
        "status": "success",
        "message": f"Status langganan {count} anggota direset ke belum lunas",
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.put("/members/{member_id}")
def update_member(member_id: str, member_data: dict):
  try:
    doc_ref = db.collection("members").document(member_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")
    payload = _encode_member_for_firestore(member_data)
    if payload:
      doc_ref.update(payload)
    return {"status": "success", "message": "Anggota berhasil diperbarui"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.delete("/members/{member_id}")
def delete_member(member_id: str):
  try:
    doc_ref = db.collection("members").document(member_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")
    doc_ref.delete()
    return {"status": "success", "message": "Anggota berhasil dihapus"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 3. ENDPOINT PEMINJAMAN & PENGEMBALIAN BUKU
# ==========================================
@app.post("/members/{member_id}/borrow")
def borrow_book_to_member(member_id: str, book: BorrowBookRequest):
  try:
    doc_ref = db.collection("members").document(member_id)
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Mahasiswa tidak ditemukan!")

    data = doc.to_dict()
    borrowed_books = data.get("borrowed_books", [])

    if any(b.get("kode") == book.kode for b in borrowed_books):
      raise HTTPException(
          status_code=400, detail="Mahasiswa ini sedang meminjam buku ini!"
      )

    sekarang = now_local()
    if book.due_at:
      batas_kembali = datetime.fromisoformat(book.due_at.replace("Z", ""))
    else:
      batas_kembali = sekarang + timedelta(days=DEFAULT_DURASI_PINJAM_HARI)

    new_borrow = {
        "kode": book.kode,
        "judul": book.judul,
        "borrowed_at": sekarang.isoformat(timespec="seconds"),
        "due_at": batas_kembali.isoformat(timespec="seconds"),
    }

    borrowed_books.append(new_borrow)
    doc_ref.update({"borrowed_books": borrowed_books})
    return {
        "status": "success",
        "message": (
            f"Buku berhasil dipinjam. Batas kembali: {new_borrow['due_at']}"
        ),
        "data": new_borrow,
    }
  except ValueError:
    raise HTTPException(
        status_code=400,
        detail=(
            "Format due_at tidak valid. Gunakan ISO format, contoh:"
            " 2026-12-10T15:30:00"
        ),
    )
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members/{member_id}/return/{book_kode}")
def return_book_from_member(member_id: str, book_kode: str):
  try:
    doc_ref = db.collection("members").document(member_id)
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Mahasiswa tidak ditemukan!")

    data = doc.to_dict()
    borrowed_books = data.get("borrowed_books", [])
    updated_books = [b for b in borrowed_books if b.get("kode") != book_kode]

    if len(updated_books) == len(borrowed_books):
      raise HTTPException(
          status_code=400,
          detail="Mahasiswa ini tidak sedang meminjam buku ini!",
      )

    doc_ref.update({"borrowed_books": updated_books})
    return {"status": "success", "message": "Buku berhasil dikembalikan"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 4. ENDPOINT KATALOG BUKU & PEMINJAM BUKU
# ==========================================
@app.get("/books", response_model=List[Dict[str, Any]])
def get_books():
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


@app.get("/books/{book_kode}/borrowers", response_model=List[Dict[str, Any]])
def get_borrowers_of_book(book_kode: str):
  try:
    docs = db.collection("members").stream()
    borrowers = []
    for doc in docs:
      m = doc.to_dict()
      for b in m.get("borrowed_books", []):
        if b.get("kode") == book_kode:
          due = check_due_status(b)
          borrowers.append({
              "nama": m.get("nama"),
              "npm": m.get("npm"),
              "prodi": m.get("prodi"),
              "foto": m.get("foto", ""),
              "borrowed_at": b.get("borrowed_at"),
              "due_at": due["due_at"],
              "status_tenggat": due["text"],
              "isOverdue": due["isOverdue"],
          })
    return borrowers
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/books")
def add_book(book: BookModel):
  try:
    doc_ref = db.collection("books").document()
    doc_ref.set(book.model_dump())
    return {
        "status": "success",
        "id": doc_ref.id,
        "message": "Buku berhasil ditambahkan",
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.put("/books/{book_id}")
def update_book(book_id: str, book_data: dict):
  try:
    doc_ref = db.collection("books").document(book_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Buku tidak ditemukan")
    doc_ref.update(book_data)
    return {"status": "success", "message": "Buku berhasil diperbarui"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.delete("/books/{book_id}")
def delete_book(book_id: str):
  try:
    doc_ref = db.collection("books").document(book_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Buku tidak ditemukan")
    doc_ref.delete()
    return {"status": "success", "message": "Buku berhasil dihapus"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 5. ENDPOINT FACE SCAN, VISITOR LOG & STATISTIK DASHBOARD
# ==========================================
@app.get("/visitor-logs", response_model=List[Dict[str, Any]])
def get_visitor_logs():
  try:
    docs = (
        db.collection("visitor_logs")
        .order_by("timestamp", direction=firestore.Query.DESCENDING)
        .limit(50)
        .stream()
    )
    result = []
    for doc in docs:
      data = doc.to_dict()
      data["id"] = doc.id
      data.pop("timestamp", None)
      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/scan-face")
def scan_face_endpoint(scan: FaceScanRequest):
  try:
    clean_npm = scan.npm.strip()

    member_photo = scan.foto or ""
    member_docs = (
        db.collection("members").where("npm", "==", clean_npm).limit(1).get()
    )
    if len(member_docs) > 0:
      m_doc = member_docs[0]
      m_data = cek_dan_update_status_langganan(m_doc.id, m_doc.to_dict())
      if not m_data.get("lunas", True):
        raise HTTPException(
            status_code=403,
            detail=(
                "Masa langganan 1 semester telah habis. Harap lakukan"
                " pembayaran perpanjangan ke admin."
            ),
        )
      if not member_photo:
        member_photo = m_data.get("foto", "")

    # Ambil log terbaru berdasarkan timestamp di Python agar tidak butuh composite index Firestore
    member_logs = (
        db.collection("visitor_logs").where("npm", "==", clean_npm).stream()
    )
    latest_log = None
    latest_key = (False, 0.0)
    for doc in member_logs:
      log_dict = doc.to_dict() or {}
      ts = log_dict.get("timestamp")
      key = (
          ts is not None,
          ts.timestamp() if hasattr(ts, "timestamp") else 0.0,
      )
      if latest_log is None or key > latest_key:
        latest_log = log_dict
        latest_key = key

    is_inside = False
    if latest_log is not None:
      last_aksi = str(latest_log.get("aksi", "")).strip().lower()
      is_inside = last_aksi in ["mengunjungi", "masuk"]

    aksi = "Keluar" if is_inside else "Mengunjungi"
    time_str = now_local().strftime("%H:%M")

    new_log = {
        "aksi": aksi,
        "user": f"{scan.nama}_{clean_npm}",
        "nama": scan.nama,
        "npm": clean_npm,
        "foto": member_photo,
        "waktu": time_str,
        "timestamp": firestore.SERVER_TIMESTAMP,
    }
    db.collection("visitor_logs").add(new_log)

    return {
        "status": "success",
        "message": (
            f"Presensi ({aksi}) berhasil dicatat untuk {scan.nama}"
            f" ({clean_npm})"
        ),
        "aksi": aksi,
        "waktu": time_str,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.get("/stats")
def get_dashboard_stats():
  try:
    members_docs = db.collection("members").stream()
    total_borrowed = 0
    overdue_count = 0
    unpaid_count = 0

    for doc in members_docs:
      m = cek_dan_update_status_langganan(doc.id, doc.to_dict())
      if m.get("lunas") is False:
        unpaid_count += 1

      borrowed_list = m.get("borrowed_books", [])
      total_borrowed += len(borrowed_list)
      for b in borrowed_list:
        due = check_due_status(b)
        if due["isOverdue"]:
          overdue_count += 1

    logs_docs = (
        db.collection("visitor_logs")
        .order_by("timestamp", direction=firestore.Query.DESCENDING)
        .stream()
    )
    evaluated_npms = set()
    inside_npms = set()
    for doc in logs_docs:
      log = doc.to_dict()
      npm = str(log.get("npm", "")).strip()
      if not npm or npm in evaluated_npms:
        continue
      evaluated_npms.add(npm)
      aksi = str(log.get("aksi", "")).strip().lower()
      if aksi in ["mengunjungi", "masuk"]:
        inside_npms.add(npm)

    overdue_str = str(overdue_count)
    return {
        "total_pengunjung": str(len(inside_npms)),
        "buku_dipinjam": str(total_borrowed),
        "buku_lewat": overdue_str,
        "buku_tenggat": overdue_str,
        "tenggat": overdue_str,
        "tunggakan_iuran": str(unpaid_count),
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))