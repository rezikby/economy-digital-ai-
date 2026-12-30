import logging

from fastapi import FastAPI, Request
from fastapi.responses import HTMLResponse, JSONResponse
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1.admin import router as admin_router
from app.api.v1.ai import router as ai_router
from app.api.v1.auth import router as auth_router
from app.api.v1.complaints import router as complaints_router
from app.api.v1.cs import router as cs_router
from app.api.v1.notifications import router as notifications_router
from app.api.v1.pembeli import router as pembeli_router
from app.api.v1.penjual import router as penjual_router
from app.core.config import settings
from app.db.supabase import SupabaseAPIError


logger = logging.getLogger(__name__)

app = FastAPI(
    title=settings.app_name,
    debug=settings.debug,
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_origin_regex=settings.cors_origin_regex,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(SupabaseAPIError)
async def handle_supabase_error(
    _: Request,
    exc: SupabaseAPIError,
) -> JSONResponse:
    logger.error("Supabase API request failed: %s", exc)
    message = str(exc)
    if exc.code in {"PGRST205", "42P01"} and "complaint" in message.lower():
        return JSONResponse(
            status_code=503,
            content={
                "detail": (
                    "Tabel komplain belum tersedia di Supabase. "
                    "Jalankan backend/supabase/complaints_migration.sql di Supabase SQL Editor, "
                    "lalu tekan Coba lagi."
                )
            },
        )
    return JSONResponse(
        status_code=502,
        content={
            "detail": message if settings.debug else "Supabase API request failed"
        },
    )


app.include_router(auth_router, prefix="/api/v1")
app.include_router(pembeli_router, prefix="/api/v1")
app.include_router(penjual_router, prefix="/api/v1")
app.include_router(admin_router, prefix="/api/v1")
app.include_router(ai_router, prefix="/api/v1")
app.include_router(complaints_router, prefix="/api/v1")
app.include_router(cs_router, prefix="/api/v1")
app.include_router(notifications_router, prefix="/api/v1")


@app.get("/health")
def health_check():
    return {"status": "ok"}


@app.get("/", response_class=HTMLResponse)
@app.get("/reset-password", response_class=HTMLResponse)
def reset_password_page():
    supa_url = (settings.supabase_url or "").rstrip("/")
    supa_key = settings.supabase_publishable_key or ""
    html = f"""<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Reset Kata Sandi — Nusaniaga</title>
  <style>
    * {{ box-sizing: border-box; font-family: system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif; }}
    body {{ margin: 0; background: #F4F7FC; color: #1E293B; display: flex; align-items: center; justify-content: center; min-height: 100vh; padding: 20px; }}
    .card {{ background: #fff; border: 1px solid #DDE5F4; border-radius: 20px; padding: 28px 24px; max-width: 420px; width: 100%; box-shadow: 0 12px 28px rgba(15,45,107,0.08); }}
    .brand {{ font-weight: 800; font-size: 20px; color: #0F2D6B; text-align: center; margin-bottom: 6px; }}
    h1 {{ font-size: 20px; color: #0F2D6B; text-align: center; margin: 0 0 6px; }}
    p.sub {{ font-size: 13px; color: #64748B; text-align: center; margin: 0 0 20px; line-height: 1.45; }}
    label {{ display: block; font-size: 13px; font-weight: 600; margin-bottom: 6px; color: #1E293B; }}
    input {{ width: 100%; padding: 12px 14px; border: 1px solid #CBD5E1; border-radius: 12px; font-size: 14px; margin-bottom: 14px; outline: none; }}
    input:focus {{ border-color: #2563EB; box-shadow: 0 0 0 3px rgba(37,99,235,0.12); }}
    button {{ width: 100%; padding: 13px; border: none; border-radius: 12px; background: #2563EB; color: #fff; font-weight: 700; font-size: 14.5px; cursor: pointer; }}
    button:disabled {{ opacity: 0.65; cursor: not-allowed; }}
    .msg {{ margin-top: 14px; padding: 11px 12px; border-radius: 10px; font-size: 13px; line-height: 1.45; display: none; }}
    .msg.ok {{ display: block; background: #DCFCE7; color: #166534; border: 1px solid #BBF7D0; }}
    .msg.err {{ display: block; background: #FEE2E2; color: #991B1B; border: 1px solid #FECACA; }}
  </style>
</head>
<body>
  <div class="card">
    <div class="brand">Nusaniaga</div>
    <h1 id="title">Reset Kata Sandi</h1>
    <p class="sub" id="subtitle">Masukkan email akun Nusaniaga Anda untuk menerima tautan reset kata sandi.</p>

    <form id="requestForm">
      <label for="email">Email Akun</label>
      <input id="email" type="email" placeholder="nama@email.com" required />
      <button id="reqBtn" type="submit">Kirim Link Reset</button>
    </form>

    <form id="resetForm" style="display:none;">
      <label for="pw1">Kata Sandi Baru</label>
      <input id="pw1" type="password" minlength="6" placeholder="Minimal 6 karakter" required />
      <label for="pw2">Ulangi Kata Sandi Baru</label>
      <input id="pw2" type="password" minlength="6" placeholder="Ketik ulang kata sandi baru" required />
      <button id="resetBtn" type="submit">Simpan Kata Sandi Baru</button>
    </form>

    <div id="statusMsg" class="msg"></div>
  </div>

  <script>
    const SUPA_URL = {supa_url!r};
    const SUPA_KEY = {supa_key!r};

    const hashParams = new URLSearchParams(window.location.hash.replace(/^#/, ''));
    const queryParams = new URLSearchParams(window.location.search);
    const accessToken = hashParams.get('access_token') || '';
    const tokenHash = queryParams.get('token_hash') || '';
    const linkType = hashParams.get('type') || queryParams.get('type') || '';

    const statusEl = document.getElementById('statusMsg');
    const reqForm = document.getElementById('requestForm');
    const resetForm = document.getElementById('resetForm');
    const titleEl = document.getElementById('title');
    const subEl = document.getElementById('subtitle');

    function showMsg(text, ok) {{
      statusEl.textContent = text;
      statusEl.className = 'msg ' + (ok ? 'ok' : 'err');
    }}

    if (accessToken || (tokenHash && linkType === 'recovery')) {{
      reqForm.style.display = 'none';
      resetForm.style.display = 'block';
      titleEl.textContent = 'Buat Kata Sandi Baru';
      subEl.textContent = 'Masukkan kata sandi baru untuk akun Nusaniaga Anda.';
    }}

    reqForm.addEventListener('submit', async (e) => {{
      e.preventDefault();
      const email = document.getElementById('email').value.trim();
      const btn = document.getElementById('reqBtn');
      btn.disabled = true;
      try {{
        const resp = await fetch(SUPA_URL + '/auth/v1/recover', {{
          method: 'POST',
          headers: {{ 'apikey': SUPA_KEY, 'Content-Type': 'application/json' }},
          body: JSON.stringify({{ email, redirect_to: window.location.origin + '/reset-password' }}),
        }});
        if (!resp.ok) {{
          const data = await resp.json().catch(() => ({{}}));
          throw new Error(data.msg || data.error_description || 'Gagal mengirim email reset.');
        }}
        showMsg('Link reset kata sandi sudah dikirim ke email Anda. Cek kotak masuk atau folder Spam.', true);
      }} catch (err) {{
        showMsg(err.message || 'Gagal mengirim email reset.', false);
      }} finally {{
        btn.disabled = false;
      }}
    }});

    resetForm.addEventListener('submit', async (e) => {{
      e.preventDefault();
      const pw1 = document.getElementById('pw1').value;
      const pw2 = document.getElementById('pw2').value;
      if (pw1.length < 6) {{
        showMsg('Kata sandi minimal 6 karakter.', false);
        return;
      }}
      if (pw1 !== pw2) {{
        showMsg('Konfirmasi kata sandi tidak cocok.', false);
        return;
      }}
      const btn = document.getElementById('resetBtn');
      btn.disabled = true;
      try {{
        let bearer = accessToken;
        if (!bearer && tokenHash) {{
          const vr = await fetch(SUPA_URL + '/auth/v1/verify', {{
            method: 'POST',
            headers: {{ 'apikey': SUPA_KEY, 'Content-Type': 'application/json' }},
            body: JSON.stringify({{ type: 'recovery', token_hash: tokenHash }}),
          }});
          const vd = await vr.json().catch(() => ({{}}));
          if (!vr.ok || !vd.access_token) {{
            throw new Error(vd.msg || 'Tautan reset sudah kedaluwarsa atau tidak valid.');
          }}
          bearer = vd.access_token;
        }}
        const resp = await fetch(SUPA_URL + '/auth/v1/user', {{
          method: 'PUT',
          headers: {{
            'apikey': SUPA_KEY,
            'Authorization': 'Bearer ' + bearer,
            'Content-Type': 'application/json',
          }},
          body: JSON.stringify({{ password: pw1 }}),
        }});
        if (!resp.ok) {{
          const data = await resp.json().catch(() => ({{}}));
          throw new Error(data.msg || data.error_description || 'Gagal memperbarui kata sandi.');
        }}
        resetForm.style.display = 'none';
        titleEl.textContent = 'Berhasil!';
        subEl.textContent = 'Kata sandi akun Nusaniaga Anda telah diperbarui.';
        showMsg('Silakan kembali ke aplikasi Nusaniaga lalu login dengan kata sandi baru.', true);
      }} catch (err) {{
        showMsg(err.message || 'Gagal memperbarui kata sandi.', false);
      }} finally {{
        btn.disabled = false;
      }}
    }});
  </script>
</body>
</html>"""
    return HTMLResponse(content=html)

