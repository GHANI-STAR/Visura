import base64
import json
import os
import firebase_admin
from firebase_admin import credentials, firestore, initialize_app


def _parse_json_credential(raw_json: str):
  info = json.loads(raw_json)
  if isinstance(info.get("private_key"), str):
    info["private_key"] = info["private_key"].replace("\\n", "\n")
  return credentials.Certificate(info)


def _build_credential():
  raw_json = (
      os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
      or os.getenv("FIREBASE_CREDENTIALS", "").strip()
  )
  if raw_json:
    return _parse_json_credential(raw_json)

  raw_b64 = os.getenv("FIREBASE_SERVICE_ACCOUNT_BASE64", "").strip()
  if raw_b64:
    decoded = base64.b64decode(raw_b64).decode("utf-8")
    return _parse_json_credential(decoded)

  env_path = (
      os.getenv("FIREBASE_CREDENTIALS_PATH", "").strip()
      or os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
  )
  if env_path and os.path.exists(env_path):
    return credentials.Certificate(env_path)

  # Secret Files Render & path lokal proyek
  current_dir = os.path.dirname(os.path.abspath(__file__))
  candidate_paths = [
      "/etc/secrets/serviceAccountKey.json",
      os.path.join(current_dir, "..", "data", "serviceAccountKey.json"),
      os.path.join(current_dir, "..", "serviceAccountKey.json"),
  ]
  for path in candidate_paths:
    if os.path.exists(path):
      return credentials.Certificate(path)

  raise RuntimeError(
      "Kredensial Firebase Admin tidak ditemukan. "
      "Atur env var FIREBASE_SERVICE_ACCOUNT_JSON, FIREBASE_CREDENTIALS, "
      "FIREBASE_SERVICE_ACCOUNT_BASE64, FIREBASE_CREDENTIALS_PATH, "
      "atau sediakan data/serviceAccountKey.json."
  )


if not firebase_admin._apps:
  cred = _build_credential()
  firebase_app = initialize_app(cred)
else:
  firebase_app = firebase_admin.get_app()

db = firestore.client()