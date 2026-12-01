import os
from firebase_admin import credentials, firestore, initialize_app

current_dir = os.path.dirname(os.path.abspath(__file__))

cred_path = os.path.join(current_dir, "..","data", "serviceAccountKey.json")

if not os.path.exists(cred_path):
  raise FileNotFoundError(
      f"File serviceAccountKey.json tidak ditemukan di: {cred_path}"
  )

cred = credentials.Certificate(cred_path)
firebase_app = initialize_app(cred)

db = firestore.client()