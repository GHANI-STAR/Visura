from datetime import datetime, timedelta, timezone
import math
import os
from typing import Any, Dict, List, Optional

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from firebase_admin import firestore
from pydantic import BaseModel
from werkzeug.security import check_password_hash, generate_password_hash

try:
  from .firebase_config import db
except ImportError:
  from firebase_config import db

app = FastAPI(
    title="Library Face Scan Backend",
    description=(
        "Backend Python Visura: Autentikasi Admin Eksklusif (Wajah / Password"
        " Switch), Validasi Silang Mahasiswa-Admin, Pinjaman 2 Menit & Denda"
    ),
    version="1.2.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ==========================================
# KONFIGURASI SISTEM (Bisa diubah via .env / dashboard hosting)
# ==========================================
DURASI_SEMESTER_HARI = int(os.getenv("DURASI_SEMESTER_HARI", "180"))
DEFAULT_DURASI_PINJAM_MENIT = int(os.getenv("LOAN_DUE_MINUTES", "2"))
DENDA_PER_MENIT = int(os.getenv("FINE_PER_MINUTE", "2000"))
SUBSCRIPTION_FEE_AMOUNT = int(os.getenv("SUBSCRIPTION_FEE_AMOUNT", "2000"))
REQUIRE_KIOSK_PRESENCE_FOR_BORROW = (
    os.getenv("REQUIRE_KIOSK_PRESENCE_FOR_BORROW", "false").lower() == "true"
)
DEFAULT_ADMIN_PASSWORD = os.getenv("DEFAULT_ADMIN_PASSWORD", "admin123")
ADMIN_FACE_THRESHOLD = float(os.getenv("ADMIN_FACE_THRESHOLD", "0.65"))
CROSS_ROLE_FACE_THRESHOLD = float(
    os.getenv("CROSS_ROLE_FACE_THRESHOLD", str(ADMIN_FACE_THRESHOLD))
)

APP_TZ_OFFSET = int(os.getenv("APP_TIMEZONE_OFFSET_HOURS", "7"))
APP_TZ = timezone(timedelta(hours=APP_TZ_OFFSET))


def now_local() -> datetime:
  return datetime.now(APP_TZ).replace(tzinfo=None)


def _parse_to_local_naive(iso_str: str) -> datetime:
  """Mengonversi string ISO (dengan/tanpa Z atau offset) ke datetime lokal tanpa tzinfo."""
  cleaned = iso_str.strip()
  if cleaned.endswith("Z"):
    cleaned = cleaned[:-1] + "+00:00"
  dt = datetime.fromisoformat(cleaned)
  if dt.tzinfo is not None:
    dt = dt.astimezone(APP_TZ).replace(tzinfo=None)
  return dt


def format_rupiah(nominal: int) -> str:
  return f"Rp{int(nominal):,}".replace(",", ".")


# ==========================================
# HEALTH CHECK
# ==========================================
@app.get("/", tags=["Health"])
def root_health():
  return {"status": "ok", "service": "Visura Library API", "version": "1.2.0"}


@app.get("/health", tags=["Health"])
def health_check():
  if db is None:
    raise HTTPException(status_code=503, detail="Firestore belum siap")
  return {
      "status": "ok",
      "database": "firestore",
      "loan_due_minutes": DEFAULT_DURASI_PINJAM_MENIT,
      "fine_per_minute": DENDA_PER_MENIT,
      "cross_role_face_threshold": CROSS_ROLE_FACE_THRESHOLD,
      "timestamp": now_local().isoformat(timespec="seconds"),
  }


# ==========================================
# PYDANTIC MODELS
# ==========================================
class BorrowedBook(BaseModel):
  kode: str
  judul: str
  borrowed_at: str
  due_at: str
  denda_lunas: bool = False
  denda_dibayar: int = 0
  denda_dibayar_at: Optional[str] = None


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
  is_inside: bool = False
  borrowed_books: List[BorrowedBook] = []
  unpaid_fines: List[Dict[str, Any]] = []
  tanggal_berakhir_langganan: Optional[str] = None


class RenewSubscriptionRequest(BaseModel):
  nominal_bayar: int = 0
  metode_pembayaran: Optional[str] = ""


class PayFineRequest(BaseModel):
  member_id: str
  kode_buku: Optional[str] = None
  nominal_bayar: Optional[int] = None
  metode_pembayaran: Optional[str] = "Tunai"
  return_overdue_books: bool = False


class PayObligationsRequest(BaseModel):
  member_id: str
  method: str = "Tunai"
  pay_subscription_fee: bool = True
  pay_book_fines: bool = True
  return_overdue_books: bool = False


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
  nama: Optional[str] = ""
  foto: Optional[str] = ""


class AdminRegisterRequest(BaseModel):
  username: str
  foto: Optional[str] = ""
  password: Optional[str] = None
  password_switch: bool = False
  face_embedding: Optional[List[float]] = None
  embedding: Optional[List[float]] = None
  embeddings: Optional[List[List[float]]] = None


class AdminLoginRequest(BaseModel):
  password: str


class AdminPasswordSwitchRequest(BaseModel):
  current_password: str
  password_switch: bool = True
  new_password: Optional[str] = None
  username: Optional[str] = None
  admin_id: Optional[str] = None


class AdminFaceLoginRequest(BaseModel):
  admin_id: Optional[str] = None
  embedding: Optional[List[float]] = None
  face_embedding: Optional[List[float]] = None
  threshold: Optional[float] = None


# ==========================================
# HELPER FUNCTIONS
# ==========================================
def _encode_biometrics_for_firestore(data: dict) -> dict:
  """Menghindari nested array di Firestore dan menjaga konsistensi field biometrik."""
  payload = dict(data)
  has_biometric = False

  if "embeddings" in payload:
    raw_embs = payload.pop("embeddings")
    if isinstance(raw_embs, list):
      encoded_angles = [
          {"v": [float(x) for x in vec]}
          for vec in raw_embs
          if isinstance(vec, list) and len(vec) > 0
      ]
      if encoded_angles:
        payload["embeddings_angles"] = encoded_angles
        has_biometric = True

  face_emb = payload.get("face_embedding")
  emb = payload.get("embedding")

  if not isinstance(face_emb, list) or len(face_emb) == 0:
    payload.pop("face_embedding", None)
    face_emb = None
  else:
    payload["face_embedding"] = [float(x) for x in face_emb]
    has_biometric = True

  if not isinstance(emb, list) or len(emb) == 0:
    payload.pop("embedding", None)
    emb = None
  else:
    payload["embedding"] = [float(x) for x in emb]
    has_biometric = True

  if face_emb is not None and emb is None:
    payload["embedding"] = payload["face_embedding"]
  elif emb is not None and face_emb is None:
    payload["face_embedding"] = payload["embedding"]

  if has_biometric:
    payload["biometrik_terdaftar"] = True

  return payload


def _decode_biometrics_from_firestore(data: dict) -> dict:
  """Mengembalikan format embeddings multi-sudut dari Firestore ke klien Flutter."""
  result = dict(data or {})
  angles = result.pop("embeddings_angles", None)
  if isinstance(angles, list) and "embeddings" not in result:
    result["embeddings"] = [
        item["v"]
        for item in angles
        if isinstance(item, dict) and isinstance(item.get("v"), list)
    ]

  if (
      isinstance(result.get("face_embedding"), list)
      and "embedding" not in result
  ):
    result["embedding"] = result["face_embedding"]
  elif (
      isinstance(result.get("embedding"), list)
      and "face_embedding" not in result
  ):
    result["face_embedding"] = result["embedding"]

  return result


def _public_admin_dict(
    doc_id: str, data: dict, include_biometrics: bool = False
) -> dict:
  decoded = _decode_biometrics_from_firestore(data or {})
  decoded.pop("password", None)
  decoded.pop("reset_code", None)
  decoded["id"] = doc_id
  decoded["username"] = str(decoded.get("username", "")).strip()
  decoded["foto"] = decoded.get("foto", "") or ""
  decoded["password_switch"] = bool(decoded.get("password_switch", False))
  decoded["is_default_password"] = bool(
      decoded.get("is_default_password", not decoded["password_switch"])
  )
  decoded.setdefault("nama", decoded["username"])
  decoded.setdefault("biometrik_terdaftar", False)
  decoded.setdefault("password_updated_at", None)
  if not include_biometrics:
    decoded.pop("face_embedding", None)
    decoded.pop("embedding", None)
    decoded.pop("embeddings", None)
  return decoded


def _cosine_similarity(
    vec_a: List[float], vec_b: List[float]
) -> Optional[float]:
  if not vec_a or not vec_b or len(vec_a) != len(vec_b):
    return None
  dot = sum(a * b for a, b in zip(vec_a, vec_b))
  norm_a = math.sqrt(sum(a * a for a in vec_a))
  norm_b = math.sqrt(sum(b * b for b in vec_b))
  if norm_a == 0.0 or norm_b == 0.0:
    return None
  return dot / (norm_a * norm_b)


def _extract_candidate_embeddings(decoded_data: dict) -> List[List[float]]:
  candidates: List[List[float]] = []
  for key in ("face_embedding", "embedding"):
    vec = decoded_data.get(key)
    if isinstance(vec, list) and len(vec) > 0:
      candidates.append([float(x) for x in vec])
  raw_embs = decoded_data.get("embeddings")
  if isinstance(raw_embs, list):
    for vec in raw_embs:
      if isinstance(vec, list) and len(vec) > 0:
        candidates.append([float(x) for x in vec])
  return candidates


def _max_embedding_similarity(
    query_embs: List[List[float]], stored_embs: List[List[float]]
) -> float:
  best = -1.0
  for q in query_embs:
    for s in stored_embs:
      score = _cosine_similarity(q, s)
      if score is not None and score > best:
        best = score
  return best


def _is_same_photo(foto_a: str, foto_b: str) -> bool:
  a = (foto_a or "").strip()
  b = (foto_b or "").strip()
  return bool(a and b and a == b)


def _check_conflict_with_members(
    username: str,
    foto: str,
    candidate_embeddings: List[List[float]],
    member_docs: Optional[list] = None,
):
  """Menolak pendaftaran admin jika identitas, foto, atau wajah sudah terdaftar sebagai mahasiswa."""
  uname_lower = username.strip().lower()
  docs = (
      member_docs
      if member_docs is not None
      else list(db.collection("members").stream())
  )
  for doc in docs:
    m = _decode_biometrics_from_firestore(doc.to_dict() or {})
    m_nama = str(m.get("nama", "")).strip()
    m_npm = str(m.get("npm", "")).strip()
    m_labels = {x.lower() for x in (m_nama, m_npm) if x}

    if uname_lower and uname_lower in m_labels:
      raise HTTPException(
          status_code=409,
          detail=(
              f"Identitas '{username.strip()}' sudah terdaftar sebagai"
              f" mahasiswa ({m_nama} / NPM: {m_npm}). Mahasiswa tidak dapat"
              " mendaftar sebagai admin."
          ),
      )

    if candidate_embeddings:
      member_embs = _extract_candidate_embeddings(m)
      best_score = _max_embedding_similarity(candidate_embeddings, member_embs)
      if best_score >= CROSS_ROLE_FACE_THRESHOLD:
        raise HTTPException(
            status_code=409,
            detail=(
                f"Wajah ini sudah terdaftar sebagai mahasiswa ({m_nama} / NPM:"
                f" {m_npm}, kemiripan: {best_score:.4f}). Mahasiswa tidak"
                " dapat mendaftar sebagai admin."
            ),
        )

    if _is_same_photo(foto, m.get("foto", "")):
      raise HTTPException(
          status_code=409,
          detail=(
              f"Foto wajah ini sudah terdaftar sebagai mahasiswa ({m_nama} /"
              f" NPM: {m_npm}). Mahasiswa tidak dapat mendaftar sebagai admin."
          ),
      )


def _check_conflict_with_admins(
    nama: str,
    npm: str,
    foto: str,
    candidate_embeddings: List[List[float]],
    admin_docs: Optional[list] = None,
):
  """Menolak pendaftaran/pembaruan mahasiswa jika identitas, foto, atau wajah sudah terdaftar sebagai admin."""
  nama_lower = nama.strip().lower()
  npm_lower = npm.strip().lower()
  docs = (
      admin_docs
      if admin_docs is not None
      else list(db.collection("admins").stream())
  )
  for doc in docs:
    a = _decode_biometrics_from_firestore(doc.to_dict() or {})
    a_uname = str(a.get("username", "")).strip()
    a_nama = str(a.get("nama", "")).strip()
    a_labels = {x.lower() for x in (a_uname, a_nama) if x}

    if (nama_lower and nama_lower in a_labels) or (
        npm_lower and npm_lower in a_labels
    ):
      raise HTTPException(
          status_code=409,
          detail=(
              f"Identitas ini sudah terdaftar sebagai admin ('{a_uname}')."
              " Admin tidak dapat mendaftar sebagai mahasiswa."
          ),
      )

    if candidate_embeddings:
      admin_embs = _extract_candidate_embeddings(a)
      best_score = _max_embedding_similarity(candidate_embeddings, admin_embs)
      if best_score >= CROSS_ROLE_FACE_THRESHOLD:
        raise HTTPException(
            status_code=409,
            detail=(
                f"Wajah ini sudah terdaftar sebagai admin ('{a_uname}',"
                f" kemiripan: {best_score:.4f}). Admin tidak dapat mendaftar"
                " sebagai mahasiswa."
            ),
        )

    if _is_same_photo(foto, a.get("foto", "")):
      raise HTTPException(
          status_code=409,
          detail=(
              f"Foto wajah ini sudah terdaftar sebagai admin ('{a_uname}')."
              " Admin tidak dapat mendaftar sebagai mahasiswa."
          ),
      )


def _is_password_used_by_other_admin(
    plain_password: str,
    exclude_doc_id: Optional[str] = None,
    admin_docs: Optional[list] = None,
) -> bool:
  docs = (
      admin_docs
      if admin_docs is not None
      else list(db.collection("admins").stream())
  )
  for doc in docs:
    if exclude_doc_id and doc.id == exclude_doc_id:
      continue
    d = doc.to_dict() or {}
    stored_hash = d.get("password", "")
    if stored_hash and check_password_hash(stored_hash, plain_password):
      return True
  return False


def cek_dan_update_status_langganan(doc_id: str, data: dict) -> dict:
  """Mengecek apakah masa langganan 1 semester (180 hari) sudah lewat tenggat."""
  tgl_berakhir_str = data.get("tanggal_berakhir_langganan")
  if tgl_berakhir_str:
    try:
      tgl_berakhir = datetime.strptime(tgl_berakhir_str, "%Y-%m-%d").date()
      if now_local().date() > tgl_berakhir and data.get("lunas", False):
        data["lunas"] = False
        data["kekurangan_iuran"] = "2.000,00"
        db.collection("members").document(doc_id).update({
            "lunas": False,
            "kekurangan_iuran": "2.000,00",
        })
    except ValueError:
      pass
  return data


def _get_latest_log_is_inside(clean_npm: str) -> bool:
  """Fallback untuk membaca status hadir dari visitor_logs (tanpa composite index)."""
  if not clean_npm:
    return False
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

  if latest_log is None:
    return False
  last_aksi = str(latest_log.get("aksi", "")).strip().lower()
  return last_aksi in ["mengunjungi", "masuk"]


def _get_member_inside_status(member_data: dict) -> bool:
  if isinstance(member_data.get("is_inside"), bool):
    return member_data["is_inside"]
  return _get_latest_log_is_inside(str(member_data.get("npm", "")).strip())


def format_durasi(delta: timedelta) -> str:
  """Mengubah selisih waktu menjadi teks hari, jam, menit, atau detik."""
  total_detik = max(0, int(delta.total_seconds()))
  hari = total_detik // 86400
  jam = (total_detik % 86400) // 3600
  menit = (total_detik % 3600) // 60
  detik = total_detik % 60

  if hari > 0:
    return f"{hari} hari {jam} jam" if jam > 0 else f"{hari} hari"
  if jam > 0:
    return f"{jam} jam {menit} mnt" if menit > 0 else f"{jam} jam"
  if menit > 0:
    return f"{menit} mnt {detik} dtk" if detik > 0 else f"{menit} mnt"
  return f"{detik} dtk"


def _parse_rupiah_amount(raw: Any, fallback: int = 0) -> int:
  if raw is None:
    return fallback
  if isinstance(raw, bool):
    return fallback
  if isinstance(raw, (int, float)):
    return round(raw)
  text = str(raw).strip()
  if not text or text == "0":
    return 0
  if "," in text:
    parts = text.split(",")
    if len(parts) == 2 and len(parts[1]) == 2 and "." in parts[0]:
      text = parts[0]
  digits = "".join(ch for ch in text if ch.isdigit())
  return int(digits) if digits else fallback


def check_due_status(book_data: dict) -> Dict[str, Any]:
  """Mengecek status tenggat buku dan menghitung denda keterlambatan per menit."""
  due_at_str = book_data.get("due_at")
  borrowed_at_str = book_data.get("borrowed_at")
  denda_lunas = bool(book_data.get("denda_lunas", False))
  denda_dibayar = int(book_data.get("denda_dibayar", 0) or 0)

  try:
    if due_at_str:
      batas_kembali = _parse_to_local_naive(due_at_str)
    elif borrowed_at_str:
      borrowed_at = _parse_to_local_naive(borrowed_at_str)
      batas_kembali = borrowed_at + timedelta(
          minutes=DEFAULT_DURASI_PINJAM_MENIT
      )
    else:
      return {
          "isOverdue": False,
          "text": "-",
          "due_at": None,
          "menit_terlambat": 0,
          "denda_terhitung": 0,
          "denda": 0,
          "denda_lunas": denda_lunas,
          "denda_dibayar": denda_dibayar,
      }

    sekarang = now_local()
    due_iso = batas_kembali.isoformat(timespec="seconds")

    if sekarang >= batas_kembali:
      selisih = sekarang - batas_kembali
      total_detik_telat = max(0, int(selisih.total_seconds()))
      menit_terlambat = (total_detik_telat // 60) + 1
      denda_terhitung = menit_terlambat * DENDA_PER_MENIT
      denda_tagihan = 0 if denda_lunas else denda_terhitung
      status_text = (
          f"Terlambat ({format_durasi(selisih)}) - Denda Lunas"
          if denda_lunas
          else (
              f"Terlambat ({format_durasi(selisih)}) -"
              f" Denda {format_rupiah(denda_tagihan)}"
          )
      )
      return {
          "isOverdue": True,
          "text": status_text,
          "due_at": due_iso,
          "menit_terlambat": menit_terlambat,
          "denda_terhitung": denda_terhitung,
          "denda": denda_tagihan,
          "denda_lunas": denda_lunas,
          "denda_dibayar": denda_dibayar,
      }
    else:
      sisa = batas_kembali - sekarang
      return {
          "isOverdue": False,
          "text": f"Sisa {format_durasi(sisa)}",
          "due_at": due_iso,
          "menit_terlambat": 0,
          "denda_terhitung": 0,
          "denda": 0,
          "denda_lunas": False,
          "denda_dibayar": denda_dibayar,
      }
  except Exception:
    return {
        "isOverdue": False,
        "text": "-",
        "due_at": due_at_str,
        "menit_terlambat": 0,
        "denda_terhitung": 0,
        "denda": 0,
        "denda_lunas": denda_lunas,
        "denda_dibayar": denda_dibayar,
    }


def _decorate_borrowed_books(borrowed_books: list):
  """Memperkaya daftar buku pinjaman dengan status tenggat & total denda belum lunas."""
  evaluated_books = []
  total_denda = 0
  for b in borrowed_books:
    due_info = check_due_status(b)
    b_copy = dict(b)
    b_copy["due_at"] = due_info["due_at"]
    b_copy["isOverdue"] = due_info["isOverdue"]
    b_copy["status_tenggat"] = due_info["text"]
    b_copy["menit_terlambat"] = due_info["menit_terlambat"]
    b_copy["denda_terhitung"] = due_info["denda_terhitung"]
    b_copy["denda"] = due_info["denda"]
    b_copy["denda_lunas"] = due_info["denda_lunas"]
    b_copy["denda_dibayar"] = due_info["denda_dibayar"]
    total_denda += due_info["denda"]
    evaluated_books.append(b_copy)
  return evaluated_books, total_denda


# ==========================================
# 1. ENDPOINT AUTENTIKASI ADMIN (FACE SCAN / PASSWORD SAJA)
# ==========================================
@app.get("/admins", response_model=List[Dict[str, Any]], tags=["Admin Auth"])
def get_admins():
  """Daftar admin beserta username, foto, status password_switch, dan embedding wajah (tanpa password)."""
  try:
    docs = db.collection("admins").stream()
    return [
        _public_admin_dict(doc.id, doc.to_dict() or {}, include_biometrics=True)
        for doc in docs
    ]
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/register", tags=["Admin Auth"])
def register_admin(admin: AdminRegisterRequest):
  """Daftar admin: 1 username unik (tetap disimpan) & 1 foto wajah. Ditolak jika sudah terdaftar sebagai mahasiswa."""
  try:
    username_clean = admin.username.strip()
    foto_clean = (admin.foto or "").strip()
    if not username_clean:
      raise HTTPException(status_code=400, detail="Username admin wajib diisi")

    candidate_embs = _extract_candidate_embeddings({
        "face_embedding": admin.face_embedding,
        "embedding": admin.embedding,
        "embeddings": admin.embeddings,
    })

    if not foto_clean and not candidate_embs:
      raise HTTPException(
          status_code=400, detail="Foto wajah atau embedding admin wajib diisi"
      )

    # Cek saling eksklusif: mahasiswa tidak bisa daftar sebagai admin
    _check_conflict_with_members(
        username=username_clean,
        foto=foto_clean,
        candidate_embeddings=candidate_embs,
    )

    all_admins = list(db.collection("admins").stream())
    for doc in all_admins:
      existing = doc.to_dict() or {}
      if (
          str(existing.get("username", "")).strip().lower()
          == username_clean.lower()
      ):
        raise HTTPException(
            status_code=400,
            detail=f"Username '{username_clean}' sudah terdaftar",
        )

    raw_password = (admin.password or "").strip()
    if raw_password and raw_password != DEFAULT_ADMIN_PASSWORD:
      if _is_password_used_by_other_admin(raw_password, admin_docs=all_admins):
        raise HTTPException(
            status_code=400,
            detail="Password sudah dipakai admin lain. Gunakan password berbeda.",
        )
      final_password = raw_password
      password_switch = True
      is_default_password = False
    else:
      if admin.password_switch:
        raise HTTPException(
            status_code=400,
            detail=(
                "Isi password baru yang berbeda dari password default saat"
                " password_switch aktif."
            ),
        )
      final_password = DEFAULT_ADMIN_PASSWORD
      password_switch = False
      is_default_password = True

    now_iso = now_local().isoformat(timespec="seconds")
    raw_payload = {
        "username": username_clean,
        "nama": username_clean,
        "foto": foto_clean,
        "password": generate_password_hash(final_password),
        "password_switch": password_switch,
        "is_default_password": is_default_password,
        "password_updated_at": now_iso,
        "biometrik_terdaftar": False,
        "face_embedding": admin.face_embedding,
        "embedding": admin.embedding,
        "embeddings": admin.embeddings,
        "created_at": now_iso,
    }
    payload = _encode_biometrics_for_firestore(raw_payload)

    doc_ref = db.collection("admins").document()
    doc_ref.set(payload)
    return {
        "status": "success",
        "id": doc_ref.id,
        "message": (
            "Akun admin berhasil didaftarkan (password pribadi)"
            if password_switch
            else "Akun admin berhasil didaftarkan (masih password default)"
        ),
        "admin": _public_admin_dict(doc_ref.id, payload),
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/login", tags=["Admin Auth"])
def login_admin(login_data: AdminLoginRequest):
  """Login admin menggunakan password saja (tanpa username). Username tetap disimpan & ikut dikembalikan."""
  try:
    if not login_data.password:
      raise HTTPException(status_code=400, detail="Password wajib diisi")

    all_admins = list(db.collection("admins").stream())
    if len(all_admins) == 0 and login_data.password.strip() in (
        DEFAULT_ADMIN_PASSWORD,
        "123",
    ):
      return {
          "status": "success",
          "message": "Login admin berhasil (mode bootstrap default)",
          "need_password_change": True,
          "admin": {
              "id": "default",
              "username": "Admin",
              "nama": "Admin",
              "foto": "",
              "password_switch": False,
              "is_default_password": True,
              "biometrik_terdaftar": False,
          },
      }

    matched = []
    for doc in all_admins:
      d = doc.to_dict() or {}
      stored_hash = d.get("password", "")
      if stored_hash and check_password_hash(stored_hash, login_data.password):
        matched.append((doc, d))

    if len(matched) == 0:
      raise HTTPException(status_code=401, detail="Password salah")
    if len(matched) > 1:
      raise HTTPException(
          status_code=409,
          detail=(
              "Password ini masih digunakan oleh lebih dari satu admin"
              " (password default). Silakan login menggunakan scan wajah lalu"
              " ubah password lewat password switch."
          ),
      )

    admin_doc, admin_dict = matched[0]
    public_admin = _public_admin_dict(admin_doc.id, admin_dict)
    return {
        "status": "success",
        "message": "Login admin berhasil",
        "need_password_change": public_admin["is_default_password"],
        "admin": public_admin,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/admin/login-face", tags=["Admin Auth"])
def login_admin_face(req: AdminFaceLoginRequest):
  """Login admin menggunakan scan wajah (kirim vektor embedding atau admin_id terverifikasi)."""
  try:
    if req.admin_id and req.admin_id.strip():
      doc_ref = db.collection("admins").document(req.admin_id.strip())
      doc = doc_ref.get()
      if not doc.exists:
        raise HTTPException(status_code=404, detail="Admin tidak ditemukan")
      public_admin = _public_admin_dict(doc.id, doc.to_dict() or {})
      return {
          "status": "success",
          "message": "Login wajah admin berhasil",
          "need_password_change": public_admin["is_default_password"],
          "admin": public_admin,
      }

    query_vec = req.embedding or req.face_embedding
    if not query_vec:
      raise HTTPException(
          status_code=400,
          detail="Kirimkan embedding/face_embedding atau admin_id",
      )

    used_threshold = (
        req.threshold if req.threshold is not None else ADMIN_FACE_THRESHOLD
    )
    query_floats = [float(x) for x in query_vec]

    best_doc_id = None
    best_data = None
    best_score = -1.0

    for doc in db.collection("admins").stream():
      decoded = _decode_biometrics_from_firestore(doc.to_dict() or {})
      candidates = _extract_candidate_embeddings(decoded)
      score = _max_embedding_similarity([query_floats], candidates)
      if score > best_score:
        best_score = score
        best_doc_id = doc.id
        best_data = decoded

    if best_doc_id is None or best_data is None or best_score < used_threshold:
      raise HTTPException(
          status_code=401,
          detail=(
              f"Wajah admin tidak dikenali (skor tertinggi: {best_score:.4f},"
              f" ambang: {used_threshold})"
          ),
      )

    public_admin = _public_admin_dict(best_doc_id, best_data)
    return {
        "status": "success",
        "message": "Login wajah admin berhasil",
        "similarity": round(best_score, 4),
        "need_password_change": public_admin["is_default_password"],
        "admin": public_admin,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.put("/admin/password-switch", tags=["Admin Auth"])
def switch_admin_password(req: AdminPasswordSwitchRequest):
  """Toggle password switch: True = ubah ke password pribadi unik, False = reset ke password default."""
  try:
    admin_id_clean = (req.admin_id or "").strip()
    username_clean = (req.username or "").strip()
    if not admin_id_clean and not username_clean:
      raise HTTPException(
          status_code=400, detail="Isi admin_id atau username admin"
      )

    all_docs = list(db.collection("admins").stream())
    target_doc = None
    target_data = None
    for doc in all_docs:
      d = doc.to_dict() or {}
      if admin_id_clean and doc.id == admin_id_clean:
        target_doc = doc
        target_data = d
        break
      if (
          username_clean
          and str(d.get("username", "")).strip().lower()
          == username_clean.lower()
      ):
        target_doc = doc
        target_data = d
        break

    if target_doc is None or target_data is None:
      raise HTTPException(status_code=404, detail="Admin tidak ditemukan")

    stored_hash = target_data.get("password", "")
    if not stored_hash or not check_password_hash(
        stored_hash, req.current_password
    ):
      raise HTTPException(status_code=401, detail="Password saat ini salah")

    now_iso = now_local().isoformat(timespec="seconds")

    if req.password_switch:
      new_pw = (req.new_password or "").strip()
      if not new_pw:
        raise HTTPException(
            status_code=400,
            detail="new_password wajib diisi saat password_switch diaktifkan",
        )
      if new_pw == DEFAULT_ADMIN_PASSWORD:
        raise HTTPException(
            status_code=400,
            detail="Password baru tidak boleh sama dengan password default",
        )
      if check_password_hash(stored_hash, new_pw):
        raise HTTPException(
            status_code=400,
            detail="Password baru harus berbeda dari password saat ini",
        )
      if _is_password_used_by_other_admin(
          new_pw, exclude_doc_id=target_doc.id, admin_docs=all_docs
      ):
        raise HTTPException(
            status_code=400,
            detail="Password sudah digunakan admin lain. Pilih password berbeda.",
        )

      update_fields = {
          "password": generate_password_hash(new_pw),
          "password_switch": True,
          "is_default_password": False,
          "password_updated_at": now_iso,
      }
      msg = "Password berhasil diubah ke password pribadi"
    else:
      update_fields = {
          "password": generate_password_hash(DEFAULT_ADMIN_PASSWORD),
          "password_switch": False,
          "is_default_password": True,
          "password_updated_at": now_iso,
      }
      msg = "Password dikembalikan ke password default"

    db.collection("admins").document(target_doc.id).update(update_fields)
    merged = {**target_data, **update_fields}
    return {
        "status": "success",
        "message": msg,
        "admin": _public_admin_dict(target_doc.id, merged),
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.delete("/admins/{admin_id}", tags=["Admin Auth"])
def delete_admin(admin_id: str):
  try:
    doc_ref = db.collection("admins").document(admin_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Admin tidak ditemukan")
    doc_ref.delete()
    return {"status": "success", "message": "Admin berhasil dihapus"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 2. ENDPOINT MANAJEMEN ANGGOTA & LANGGANAN
# ==========================================
@app.get("/members", response_model=List[Dict[str, Any]], tags=["Members"])
def get_members():
  try:
    docs = db.collection("members").stream()
    result = []
    for doc in docs:
      data = _decode_biometrics_from_firestore(doc.to_dict() or {})
      data["id"] = doc.id
      data = cek_dan_update_status_langganan(doc.id, data)

      is_inside = _get_member_inside_status(data)
      data["is_inside"] = is_inside
      data["status_kehadiran"] = "Masuk" if is_inside else "Keluar"

      evaluated_books, total_denda = _decorate_borrowed_books(
          data.get("borrowed_books", [])
      )
      raw_unpaid_fines = data.get("unpaid_fines") or []
      unpaid_fines = [f for f in raw_unpaid_fines if isinstance(f, dict)]
      returned_fine_total = sum(
          _parse_rupiah_amount(f.get("amount"), 0) for f in unpaid_fines
      )
      data["borrowed_books"] = evaluated_books
      data["unpaid_fines"] = unpaid_fines
      data["total_denda"] = total_denda + returned_fine_total
      data["has_unpaid_fine"] = data["total_denda"] > 0

      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members", tags=["Members"])
def add_member(member: MemberModel):
  """Daftar mahasiswa. Ditolak jika identitas, foto, atau wajah sudah terdaftar sebagai admin."""
  try:
    nama_clean = member.nama.strip()
    npm_clean = member.npm.strip()
    foto_clean = (member.foto or "").strip()

    candidate_embs = _extract_candidate_embeddings({
        "face_embedding": member.face_embedding,
        "embedding": member.embedding,
        "embeddings": member.embeddings,
    })

    # Cek saling eksklusif: admin tidak bisa daftar sebagai mahasiswa
    _check_conflict_with_admins(
        nama=nama_clean,
        npm=npm_clean,
        foto=foto_clean,
        candidate_embeddings=candidate_embs,
    )

    hari_ini = now_local().date()
    doc_ref = db.collection("members").document()
    member_data = _encode_biometrics_for_firestore(member.model_dump())

    member_data["nama"] = nama_clean
    member_data["npm"] = npm_clean
    member_data["is_inside"] = False
    member_data["status_kehadiran"] = "Keluar"
    member_data["unpaid_fines"] = member_data.get("unpaid_fines") or []

    if member.lunas:
      tgl_berakhir = hari_ini + timedelta(days=DURASI_SEMESTER_HARI)
      member_data["lunas"] = True
      member_data["kekurangan_iuran"] = "0"
      member_data["tagihan"] = "0"
      member_data["tanggal_berakhir_langganan"] = tgl_berakhir.strftime(
          "%Y-%m-%d"
      )
      status_msg = (
          f"Lunas, aktif s/d {member_data['tanggal_berakhir_langganan']}"
      )
    else:
      member_data["lunas"] = False
      member_data["kekurangan_iuran"] = member.kekurangan_iuran or "2.000,00"
      member_data["tagihan"] = member.tagihan or "2.000,00"
      member_data["tanggal_berakhir_langganan"] = None
      status_msg = "Belum lunas iuran"

    doc_ref.set(member_data)
    return {
        "status": "success",
        "id": doc_ref.id,
        "message": f"Anggota berhasil ditambahkan ({status_msg})",
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members/{member_id}/renew", tags=["Members"])
def renew_member_subscription(member_id: str, req: RenewSubscriptionRequest):
  try:
    doc_ref = db.collection("members").document(member_id)
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")

    m_data = doc.to_dict() or {}
    hari_ini = now_local().date()
    tgl_berakhir_baru = hari_ini + timedelta(days=DURASI_SEMESTER_HARI)
    paid_sub = (
        req.nominal_bayar if req.nominal_bayar > 0 else SUBSCRIPTION_FEE_AMOUNT
    )
    metode = (req.metode_pembayaran or "Tunai").strip() or "Tunai"
    paid_at_iso = now_local().isoformat(timespec="seconds")

    update_payload = {
        "lunas": True,
        "kekurangan_iuran": "0",
        "tagihan": "0",
        "nominal_bayar": paid_sub,
        "tanggal_berakhir_langganan": tgl_berakhir_baru.strftime("%Y-%m-%d"),
        "metode_pembayaran": metode,
    }

    doc_ref.update(update_payload)

    db.collection("payments").add({
        "jenis": "iuran",
        "member_id": member_id,
        "nama": m_data.get("nama", ""),
        "npm": m_data.get("npm", ""),
        "prodi": m_data.get("prodi", "-"),
        "method": metode,
        "metode_pembayaran": metode,
        "amount": paid_sub,
        "nominal_bayar": paid_sub,
        "subscription_paid": paid_sub,
        "fine_paid": 0,
        "items": ["Iuran Perpustakaan"],
        "keterangan": (
            f"Perpanjangan iuran s/d {tgl_berakhir_baru.strftime('%Y-%m-%d')}"
        ),
        "paid_at": paid_at_iso,
        "timestamp": firestore.SERVER_TIMESTAMP,
    })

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


@app.post("/members/reset-semester", tags=["Members"])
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


@app.put("/members/{member_id}", tags=["Members"])
def update_member(member_id: str, member_data: dict):
  try:
    doc_ref = db.collection("members").document(member_id)
    if not doc_ref.get().exists:
      raise HTTPException(status_code=404, detail="Anggota tidak ditemukan")

    # Jika memperbarui identitas atau biometrik, cek bentrok terhadap data admin
    has_identity_update = any(
        k in member_data
        for k in (
            "nama",
            "npm",
            "foto",
            "face_embedding",
            "embedding",
            "embeddings",
            "embeddings_angles",
        )
    )
    if has_identity_update:
      decoded_incoming = _decode_biometrics_from_firestore(dict(member_data))
      incoming_embs = _extract_candidate_embeddings(decoded_incoming)
      _check_conflict_with_admins(
          nama=(
              str(member_data["nama"])
              if "nama" in member_data and member_data["nama"] is not None
              else ""
          ),
          npm=(
              str(member_data["npm"])
              if "npm" in member_data and member_data["npm"] is not None
              else ""
          ),
          foto=(
              str(member_data["foto"])
              if "foto" in member_data and member_data["foto"] is not None
              else ""
          ),
          candidate_embeddings=incoming_embs,
      )

    payload = _encode_biometrics_for_firestore(member_data)
    if payload:
      doc_ref.update(payload)
    return {"status": "success", "message": "Anggota berhasil diperbarui"}
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.delete("/members/{member_id}", tags=["Members"])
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
@app.post("/members/{member_id}/borrow", tags=["Books & Loans"])
def borrow_book_to_member(member_id: str, book: BorrowBookRequest):
  try:
    doc_ref = db.collection("members").document(member_id)
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Mahasiswa tidak ditemukan!")

    data = cek_dan_update_status_langganan(member_id, doc.to_dict() or {})

    # Validasi 1: Sudah bayar iuran
    if (
        not data.get("lunas", False)
        or _parse_rupiah_amount(data.get("kekurangan_iuran"), 0) > 0
    ):
      raise HTTPException(
          status_code=403,
          detail=(
              "Mahasiswa belum membayar iuran semester. Harap lunasi iuran"
              " terlebih dahulu."
          ),
      )

    # Validasi 2: Opsional - Sudah presensi masuk di Kiosk perpustakaan
    if REQUIRE_KIOSK_PRESENCE_FOR_BORROW and not _get_member_inside_status(data):
      raise HTTPException(
          status_code=403,
          detail=(
              "Mahasiswa belum melakukan presensi masuk di Kiosk perpustakaan."
          ),
      )

    borrowed_books = data.get("borrowed_books", [])
    if any(b.get("kode") == book.kode for b in borrowed_books):
      raise HTTPException(
          status_code=400, detail="Mahasiswa ini sedang meminjam buku ini!"
      )

    sekarang = now_local()
    if book.due_at and book.due_at.strip():
      batas_kembali = _parse_to_local_naive(book.due_at)
    else:
      batas_kembali = sekarang + timedelta(minutes=DEFAULT_DURASI_PINJAM_MENIT)

    new_borrow = {
        "kode": book.kode.strip(),
        "judul": book.judul.strip(),
        "borrowed_at": sekarang.isoformat(timespec="seconds"),
        "due_at": batas_kembali.isoformat(timespec="seconds"),
        "denda_lunas": False,
        "denda_dibayar": 0,
        "denda_dibayar_at": None,
    }

    borrowed_books.append(new_borrow)
    doc_ref.update({"borrowed_books": borrowed_books})
    return {
        "status": "success",
        "message": (
            f"Buku berhasil dipinjam. Batas kembali: {new_borrow['due_at']}"
            f" ({DEFAULT_DURASI_PINJAM_MENIT} menit)"
        ),
        "data": new_borrow,
    }
  except ValueError:
    raise HTTPException(
        status_code=400,
        detail=(
            "Format due_at tidak valid. Gunakan ISO format, contoh:"
            " 2026-12-18T20:30:00"
        ),
    )
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/members/{member_id}/return/{book_kode}", tags=["Books & Loans"])
def return_book_from_member(member_id: str, book_kode: str):
  try:
    doc_ref = db.collection("members").document(member_id)
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Mahasiswa tidak ditemukan!")

    data = doc.to_dict() or {}
    borrowed_books = data.get("borrowed_books", [])

    target_book = None
    updated_books = []
    for b in borrowed_books:
      if b.get("kode") == book_kode and target_book is None:
        target_book = b
      else:
        updated_books.append(b)

    if target_book is None:
      raise HTTPException(
          status_code=400,
          detail="Mahasiswa ini tidak sedang meminjam buku ini!",
      )

    due_info = check_due_status(target_book)
    fine_amount = 0
    unpaid_fines = [
        dict(f) for f in (data.get("unpaid_fines") or []) if isinstance(f, dict)
    ]
    if (
        due_info["isOverdue"]
        and due_info["denda"] > 0
        and not due_info["denda_lunas"]
    ):
      fine_amount = due_info["denda"]
      returned_at_iso = now_local().isoformat(timespec="seconds")
      unpaid_fines.append({
          "id": (
              f"fine_{int(now_local().timestamp() * 1000)}_"
              f"{target_book.get('kode', book_kode)}"
          ),
          "kode": target_book.get("kode", book_kode),
          "judul": target_book.get("judul", "Buku"),
          "amount": fine_amount,
          "late_text": due_info["text"],
          "borrowed_at": target_book.get("borrowed_at"),
          "due_at": due_info["due_at"],
          "returned_at": returned_at_iso,
          "source": "returned",
      })

    doc_ref.update({
        "borrowed_books": updated_books,
        "unpaid_fines": unpaid_fines,
    })
    return {
        "status": "success",
        "message": "Buku berhasil dikembalikan",
        "fineAmount": fine_amount,
        "bookTitle": target_book.get("judul", "Buku"),
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 4. ENDPOINT DENDA & PEMBAYARAN
# ==========================================
@app.get("/fines", tags=["Payments & Fines"])
def get_unpaid_fines():
  """Daftar seluruh mahasiswa yang memiliki denda buku belum dibayar."""
  try:
    items = []
    grand_total = 0
    for doc in db.collection("members").stream():
      m = doc.to_dict() or {}
      evaluated_books, active_denda = _decorate_borrowed_books(
          m.get("borrowed_books", [])
      )
      unpaid_books = [b for b in evaluated_books if b["denda"] > 0]
      returned_fines = [
          f
          for f in (m.get("unpaid_fines") or [])
          if isinstance(f, dict) and _parse_rupiah_amount(f.get("amount"), 0) > 0
      ]
      returned_total = sum(
          _parse_rupiah_amount(f.get("amount"), 0) for f in returned_fines
      )
      total_denda = active_denda + returned_total
      if unpaid_books or returned_fines:
        grand_total += total_denda
        items.append({
            "member_id": doc.id,
            "nama": m.get("nama", ""),
            "npm": m.get("npm", ""),
            "prodi": m.get("prodi", ""),
            "total_denda": total_denda,
            "buku_berdenda": unpaid_books,
            "unpaid_fines": returned_fines,
        })
    return {
        "grand_total_denda": grand_total,
        "jumlah_mahasiswa_berdenda": len(items),
        "data": items,
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/payments/denda", tags=["Payments & Fines"])
def pay_book_fine(req: PayFineRequest):
  """Melunasi denda satu buku (isi kode_buku) atau seluruh denda member (kosongkan kode_buku)."""
  try:
    doc_ref = db.collection("members").document(req.member_id.strip())
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Mahasiswa tidak ditemukan")

    m_data = doc.to_dict() or {}
    borrowed_books = [
        dict(b) for b in (m_data.get("borrowed_books") or []) if isinstance(b, dict)
    ]
    unpaid_fines = [
        dict(f) for f in (m_data.get("unpaid_fines") or []) if isinstance(f, dict)
    ]
    target_kode = (req.kode_buku or "").strip()

    to_pay_indices = set()
    to_pay_returned_indices = set()
    paid_items = []
    item_labels = []
    total_tagihan = 0
    found_target_book = False

    for idx, b in enumerate(borrowed_books):
      if target_kode and b.get("kode") != target_kode:
        continue
      found_target_book = True
      due_info = check_due_status(b)
      if due_info["denda"] > 0 and not due_info["denda_lunas"]:
        to_pay_indices.add(idx)
        paid_items.append({
            "kode": b.get("kode", ""),
            "judul": b.get("judul", ""),
            "menit_terlambat": due_info["menit_terlambat"],
            "denda": due_info["denda"],
        })
        item_labels.append(f'Denda "{b.get("judul", "Buku")}"')
        total_tagihan += due_info["denda"]

    for idx, f in enumerate(unpaid_fines):
      if target_kode and f.get("kode") != target_kode:
        continue
      found_target_book = True
      amt = _parse_rupiah_amount(f.get("amount"), 0)
      if amt > 0:
        to_pay_returned_indices.add(idx)
        paid_items.append({
            "kode": f.get("kode", ""),
            "judul": f.get("judul", ""),
            "menit_terlambat": 0,
            "denda": amt,
        })
        item_labels.append(f'Denda "{f.get("judul", "Buku")}"')
        total_tagihan += amt

    if target_kode and not found_target_book:
      raise HTTPException(
          status_code=404,
          detail=(
              f"Buku dengan kode '{target_kode}' tidak memiliki tagihan pada"
              " mahasiswa ini"
          ),
      )

    if total_tagihan == 0:
      raise HTTPException(
          status_code=400,
          detail="Tidak ada denda buku yang perlu dibayar",
      )

    nominal_bayar = (
        req.nominal_bayar if req.nominal_bayar is not None else total_tagihan
    )
    if nominal_bayar < total_tagihan:
      raise HTTPException(
          status_code=400,
          detail=(
              f"Nominal bayar kurang. Total denda {format_rupiah(total_tagihan)},"
              f" diterima {format_rupiah(nominal_bayar)}"
          ),
      )

    sekarang = now_local()
    paid_at_iso = sekarang.isoformat(timespec="seconds")
    extended_due_iso = (
        sekarang + timedelta(minutes=DEFAULT_DURASI_PINJAM_MENIT)
    ).isoformat(timespec="seconds")

    updated_borrowed = []
    for idx, b in enumerate(borrowed_books):
      if idx in to_pay_indices:
        if not req.return_overdue_books:
          due_info = check_due_status(b)
          b["due_at"] = extended_due_iso
          b["denda_lunas"] = False
          b["denda_dibayar"] = due_info["denda"]
          b["denda_dibayar_at"] = paid_at_iso
          updated_borrowed.append(b)
      else:
        updated_borrowed.append(b)

    remaining_unpaid_fines = [
        f
        for idx, f in enumerate(unpaid_fines)
        if idx not in to_pay_returned_indices
    ]

    doc_ref.update({
        "borrowed_books": updated_borrowed,
        "unpaid_fines": remaining_unpaid_fines,
    })

    metode = (req.metode_pembayaran or "Tunai").strip() or "Tunai"
    payment_record = {
        "jenis": "denda",
        "member_id": doc.id,
        "nama": m_data.get("nama", ""),
        "npm": m_data.get("npm", ""),
        "prodi": m_data.get("prodi", "-"),
        "method": metode,
        "metode_pembayaran": metode,
        "amount": total_tagihan,
        "nominal_tagihan": total_tagihan,
        "nominal_bayar": nominal_bayar,
        "kembalian": nominal_bayar - total_tagihan,
        "subscription_paid": 0,
        "fine_paid": total_tagihan,
        "items": item_labels,
        "detail_items": paid_items,
        "paid_at": paid_at_iso,
        "timestamp": firestore.SERVER_TIMESTAMP,
    }
    pay_ref = db.collection("payments").add(payment_record)

    return {
        "status": "success",
        "payment_id": pay_ref[1].id,
        "message": (
            f"Denda sebesar {format_rupiah(total_tagihan)} berhasil dilunasi"
        ),
        "nominal_tagihan": total_tagihan,
        "nominal_bayar": nominal_bayar,
        "kembalian": nominal_bayar - total_tagihan,
        "items": paid_items,
        "paid_at": paid_at_iso,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/payments/obligations", tags=["Payments & Fines"])
def pay_member_obligations(req: PayObligationsRequest):
  """Melunasi iuran semester dan/atau seluruh denda buku (aktif maupun yang sudah dikembalikan)."""
  try:
    doc_ref = db.collection("members").document(req.member_id.strip())
    doc = doc_ref.get()
    if not doc.exists:
      raise HTTPException(status_code=404, detail="Mahasiswa tidak ditemukan")

    m_data = cek_dan_update_status_langganan(doc.id, doc.to_dict() or {})
    sekarang = now_local()
    paid_at_iso = sekarang.isoformat(timespec="seconds")
    extended_due_iso = (
        sekarang + timedelta(minutes=DEFAULT_DURASI_PINJAM_MENIT)
    ).isoformat(timespec="seconds")
    tgl_berakhir_baru = (
        sekarang.date() + timedelta(days=DURASI_SEMESTER_HARI)
    ).strftime("%Y-%m-%d")

    paid_subscription = 0
    paid_fines = 0
    paid_items: List[str] = []
    update_fields: Dict[str, Any] = {}
    metode = (req.method or "Tunai").strip() or "Tunai"

    remaining_sub = _parse_rupiah_amount(m_data.get("kekurangan_iuran"), 0)
    has_unpaid_sub = (not m_data.get("lunas", False)) or remaining_sub > 0

    if req.pay_subscription_fee and has_unpaid_sub:
      sub_amount = (
          remaining_sub if remaining_sub > 0 else SUBSCRIPTION_FEE_AMOUNT
      )
      paid_subscription = sub_amount
      update_fields.update({
          "lunas": True,
          "kekurangan_iuran": "0",
          "tagihan": "0",
          "nominal_bayar": sub_amount,
          "tanggal_berakhir_langganan": tgl_berakhir_baru,
          "metode_pembayaran": metode,
      })
      paid_items.append("Iuran Perpustakaan")

    if req.pay_book_fines:
      raw_unpaid_fines = m_data.get("unpaid_fines") or []
      for f in raw_unpaid_fines:
        if isinstance(f, dict):
          amt = _parse_rupiah_amount(f.get("amount"), 0)
          if amt > 0:
            paid_fines += amt
            paid_items.append(f'Denda "{f.get("judul", "Buku")}"')
      update_fields["unpaid_fines"] = []

      raw_borrowed = m_data.get("borrowed_books") or []
      updated_borrowed = []
      for b in raw_borrowed:
        if not isinstance(b, dict):
          continue
        b_copy = dict(b)
        due_info = check_due_status(b_copy)
        if (
            due_info["isOverdue"]
            and due_info["denda"] > 0
            and not due_info["denda_lunas"]
        ):
          paid_fines += due_info["denda"]
          paid_items.append(f'Denda "{b_copy.get("judul", "Buku")}"')
          if not req.return_overdue_books:
            b_copy["due_at"] = extended_due_iso
            b_copy["denda_lunas"] = False
            b_copy["denda_dibayar"] = due_info["denda"]
            b_copy["denda_dibayar_at"] = paid_at_iso
            updated_borrowed.append(b_copy)
        else:
          updated_borrowed.append(b_copy)
      update_fields["borrowed_books"] = updated_borrowed

    total_paid = paid_subscription + paid_fines
    if total_paid > 0:
      if update_fields:
        doc_ref.update(update_fields)
      jenis = (
          "campuran"
          if (paid_subscription > 0 and paid_fines > 0)
          else ("denda" if paid_fines > 0 else "iuran")
      )
      db.collection("payments").add({
          "jenis": jenis,
          "member_id": doc.id,
          "nama": m_data.get("nama", ""),
          "npm": m_data.get("npm", ""),
          "prodi": m_data.get("prodi", "-"),
          "method": metode,
          "metode_pembayaran": metode,
          "amount": total_paid,
          "nominal_bayar": total_paid,
          "subscription_paid": paid_subscription,
          "fine_paid": paid_fines,
          "items": paid_items,
          "paid_at": paid_at_iso,
          "timestamp": firestore.SERVER_TIMESTAMP,
      })

    return {
        "status": "success",
        "error": None,
        "paidAmount": total_paid,
        "subscriptionPaid": paid_subscription,
        "finePaid": paid_fines,
        "items": paid_items,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.get(
    "/payments", response_model=List[Dict[str, Any]], tags=["Payments & Fines"]
)
def get_payments(
    jenis: Optional[str] = None, member_id: Optional[str] = None
):
  """Riwayat pembayaran iuran & denda (bisa difilter dengan ?jenis=denda atau ?jenis=iuran)."""
  try:
    entries = []
    for doc in db.collection("payments").stream():
      d = doc.to_dict() or {}
      if jenis and str(d.get("jenis", "")).lower() != jenis.strip().lower():
        continue
      if member_id and d.get("member_id") != member_id.strip():
        continue
      ts = d.pop("timestamp", None)
      sort_key = ts.timestamp() if hasattr(ts, "timestamp") else 0.0
      d["id"] = doc.id
      entries.append((sort_key, d))

    entries.sort(key=lambda item: item[0], reverse=True)
    return [item[1] for item in entries]
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


# ==========================================
# 5. ENDPOINT KATALOG BUKU & PEMINJAM BUKU
# ==========================================
@app.get("/books", response_model=List[Dict[str, Any]], tags=["Books & Loans"])
def get_books():
  try:
    docs = db.collection("books").stream()
    result = []
    for doc in docs:
      data = doc.to_dict() or {}
      data["id"] = doc.id
      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.get(
    "/books/{book_kode}/borrowers",
    response_model=List[Dict[str, Any]],
    tags=["Books & Loans"],
)
def get_borrowers_of_book(book_kode: str):
  try:
    docs = db.collection("members").stream()
    borrowers = []
    for doc in docs:
      m = doc.to_dict() or {}
      for b in m.get("borrowed_books", []):
        if b.get("kode") == book_kode:
          due = check_due_status(b)
          borrowers.append({
              "member_id": doc.id,
              "nama": m.get("nama"),
              "npm": m.get("npm"),
              "prodi": m.get("prodi"),
              "foto": m.get("foto", ""),
              "borrowed_at": b.get("borrowed_at"),
              "due_at": due["due_at"],
              "status_tenggat": due["text"],
              "isOverdue": due["isOverdue"],
              "menit_terlambat": due["menit_terlambat"],
              "denda": due["denda"],
              "denda_lunas": due["denda_lunas"],
          })
    return borrowers
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/books", tags=["Books & Loans"])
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


@app.put("/books/{book_id}", tags=["Books & Loans"])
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


@app.delete("/books/{book_id}", tags=["Books & Loans"])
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
# 6. ENDPOINT FACE SCAN, VISITOR LOG & STATISTIK DASHBOARD
# ==========================================
@app.get(
    "/visitor-logs", response_model=List[Dict[str, Any]], tags=["Kiosk & Stats"]
)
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
      data = doc.to_dict() or {}
      data["id"] = doc.id
      data.pop("timestamp", None)
      result.append(data)
    return result
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.post("/scan-face", tags=["Kiosk & Stats"])
def scan_face_endpoint(scan: FaceScanRequest):
  try:
    clean_npm = scan.npm.strip()
    if not clean_npm:
      raise HTTPException(status_code=400, detail="NPM wajib diisi")

    member_docs = (
        db.collection("members").where("npm", "==", clean_npm).limit(1).get()
    )
    if len(member_docs) == 0:
      raise HTTPException(
          status_code=404,
          detail=f"Mahasiswa dengan NPM {clean_npm} tidak ditemukan",
      )

    m_doc = member_docs[0]
    m_data = cek_dan_update_status_langganan(m_doc.id, m_doc.to_dict() or {})

    is_inside = _get_member_inside_status(m_data)
    aksi = "Keluar" if is_inside else "Mengunjungi"

    # Hanya blokir saat MASUK jika iuran belum lunas
    if aksi == "Mengunjungi" and (
        not m_data.get("lunas", False)
        or _parse_rupiah_amount(m_data.get("kekurangan_iuran"), 0) > 0
    ):
      raise HTTPException(
          status_code=403,
          detail=(
              "Masa langganan 1 semester telah habis / belum lunas. Harap"
              " lakukan pembayaran perpanjangan ke admin."
          ),
      )

    new_is_inside = not is_inside
    status_kehadiran = "Masuk" if new_is_inside else "Keluar"
    nama_final = (scan.nama or "").strip() or m_data.get("nama", "")
    member_photo = scan.foto or m_data.get("foto", "")
    sekarang = now_local()
    time_str = sekarang.strftime("%H:%M")

    new_log = {
        "aksi": aksi,
        "user": f"{nama_final}_{clean_npm}",
        "nama": nama_final,
        "npm": clean_npm,
        "foto": member_photo,
        "waktu": time_str,
        "timestamp": firestore.SERVER_TIMESTAMP,
    }
    db.collection("visitor_logs").add(new_log)

    db.collection("members").document(m_doc.id).update({
        "is_inside": new_is_inside,
        "status_kehadiran": status_kehadiran,
        "last_scan_at": time_str,
        "last_scan_date": sekarang.strftime("%Y-%m-%d"),
    })

    return {
        "status": "success",
        "message": (
            f"Presensi ({aksi}) berhasil dicatat untuk {nama_final}"
            f" ({clean_npm})"
        ),
        "member_id": m_doc.id,
        "aksi": aksi,
        "is_inside": new_is_inside,
        "status_kehadiran": status_kehadiran,
        "waktu": time_str,
    }
  except HTTPException:
    raise
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))


@app.get("/stats", tags=["Kiosk & Stats"])
def get_dashboard_stats():
  try:
    members_docs = list(db.collection("members").stream())
    total_borrowed = 0
    overdue_count = 0
    unpaid_count = 0
    total_denda_aktif = 0
    inside_count = 0

    for doc in members_docs:
      m = cek_dan_update_status_langganan(doc.id, doc.to_dict() or {})
      remaining_sub = _parse_rupiah_amount(m.get("kekurangan_iuran"), 0)
      has_unpaid_sub = (not m.get("lunas", False)) or remaining_sub > 0

      if _get_member_inside_status(m):
        inside_count += 1

      member_denda = 0
      for f in m.get("unpaid_fines") or []:
        if isinstance(f, dict):
          member_denda += _parse_rupiah_amount(f.get("amount"), 0)

      borrowed_list = m.get("borrowed_books", [])
      total_borrowed += len(borrowed_list)
      for b in borrowed_list:
        due = check_due_status(b)
        if due["isOverdue"]:
          overdue_count += 1
        member_denda += due["denda"]

      total_denda_aktif += member_denda
      if has_unpaid_sub or member_denda > 0:
        unpaid_count += 1

    overdue_str = str(overdue_count)
    return {
        "total_pengunjung": str(inside_count),
        "buku_dipinjam": str(total_borrowed),
        "buku_lewat": overdue_str,
        "buku_tenggat": overdue_str,
        "tenggat": overdue_str,
        "tunggakan_iuran": str(unpaid_count),
        "total_denda_aktif": str(total_denda_aktif),
    }
  except Exception as e:
    raise HTTPException(status_code=500, detail=str(e))