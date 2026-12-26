import unittest
import uuid
from contextlib import contextmanager
from unittest.mock import patch
from uuid import UUID

from fastapi.testclient import TestClient

from app.api.deps import get_current_user
from app.core.security import UserRole
from app.main import app
from app.models.user import User

BUYER_ID = "11111111-1111-4111-8111-111111111111"
OTHER_BUYER_ID = "22222222-2222-4222-8222-222222222222"
SELLER_ID = "33333333-3333-4333-8333-333333333333"
OTHER_SELLER_ID = "44444444-4444-4444-8444-444444444444"
ADMIN_ID = "55555555-5555-4555-8555-555555555555"
ORDER_ID = "66666666-6666-4666-8666-666666666666"
COMPLAINT_ID = "77777777-7777-4777-8777-777777777777"
ATT_ID = "88888888-8888-4888-8888-888888888888"


def _user(uid: str, role: UserRole, name: str = "User") -> User:
    return User(
        id=UUID(uid),
        name=name,
        email=f"{name.lower()}@example.com",
        role=role,
        access_token=f"{role.value}-jwt",
    )


@contextmanager
def _as_user(user: User):
    app.dependency_overrides[get_current_user] = lambda: user
    try:
        yield
    finally:
        app.dependency_overrides.pop(get_current_user, None)


@contextmanager
def _as_admin():
    with patch(
        "app.api.v1.complaints.verify_superadmin_access_token",
        return_value={
            "user_id": ADMIN_ID,
            "email": "admin@example.com",
            "display_name": "Super Admin",
        },
    ):
        yield


class _InMemoryComplaintStore:
    def __init__(self) -> None:
        self.profiles = [
            {
                "id": BUYER_ID,
                "name": "Budi Pembeli",
                "full_name": "Budi Pembeli",
                "email": "budi@example.com",
                "role": "pembeli",
                "is_superadmin": False,
                "account_status": "ACTIVE",
            },
            {
                "id": SELLER_ID,
                "name": "Toko Berkah",
                "full_name": "Toko Berkah",
                "email": "toko@example.com",
                "role": "penjual",
                "is_superadmin": False,
                "account_status": "ACTIVE",
            },
            {
                "id": ADMIN_ID,
                "name": "Super Admin",
                "full_name": "Super Admin",
                "email": "admin@example.com",
                "role": "superadmin",
                "is_superadmin": True,
                "account_status": "ACTIVE",
            },
        ]
        self.orders = [
            {
                "id": ORDER_ID,
                "buyer_id": BUYER_ID,
                "seller_id": SELLER_ID,
                "business_id": "99999999-9999-4999-8999-999999999999",
                "status": "shipped",
                "total": 125000,
                "product_name": "Kopi Arabika 500g",
                "quantity": 2,
                "buyer_name": "Budi Pembeli",
                "created_at": "2026-12-25T10:00:00+00:00",
            }
        ]
        self.complaints: list[dict] = []
        self.messages: list[dict] = []
        self.attachments: list[dict] = []
        self.events: list[dict] = []
        self.notifications: list[dict] = []
        self.ai_audit_logs: list[dict] = []
        self.storage_uploads: list[dict] = []

    def _matches(self, row: dict, params: dict[str, str]) -> bool:
        for key, val in params.items():
            if key in {"select", "order", "limit", "offset"}:
                continue
            if key == "or":
                inner = val.strip("()")
                clauses = inner.split(",")
                matched = False
                for clause in clauses:
                    if ".eq." in clause:
                        col, target = clause.split(".eq.", 1)
                        if str(row.get(col)).lower() == target.lower():
                            matched = True
                    elif ".ilike." in clause:
                        col, pat = clause.split(".ilike.", 1)
                        needle = pat.strip("*").lower()
                        if needle in str(row.get(col) or "").lower():
                            matched = True
                if not matched:
                    return False
                continue

            if val.startswith("eq."):
                target = val[3:]
                if str(row.get(key)).lower() != target.lower():
                    return False
            elif val.startswith("neq."):
                target = val[4:]
                if str(row.get(key)).lower() == target.lower():
                    return False
            elif val.startswith("in.(") and val.endswith(")"):
                items = {x.strip().lower() for x in val[4:-1].split(",") if x.strip()}
                if str(row.get(key)).lower() not in items:
                    return False
        return True

    def service_request(
        self,
        method: str,
        resource: str,
        *,
        params: dict[str, str] | None = None,
        payload: dict | None = None,
        prefer: str | None = None,
    ):
        params = params or {}
        table = resource.removeprefix("rest/v1/")
        table_map = {
            "profiles": self.profiles,
            "orders": self.orders,
            "complaints": self.complaints,
            "complaint_messages": self.messages,
            "complaint_attachments": self.attachments,
            "complaint_events": self.events,
            "notifications": self.notifications,
            "ai_audit_logs": self.ai_audit_logs,
        }
        rows = table_map.get(table, [])

        if method == "GET":
            matched = [dict(r) for r in rows if self._matches(r, params)]
            if "limit" in params:
                matched = matched[: int(params["limit"])]
            return matched

        if method == "POST":
            new_row = dict(payload or {})
            if table == "complaints":
                new_row.setdefault("id", COMPLAINT_ID)
                new_row.setdefault("reopened_count", 0)
            elif table == "complaint_messages":
                new_row.setdefault(
                    "id", f"msg-{len(self.messages) + 1}"
                )
            elif table == "complaint_attachments":
                new_row.setdefault("id", ATT_ID)
            elif table == "complaint_events":
                new_row.setdefault("id", f"evt-{len(self.events) + 1}")
            elif table == "notifications":
                new_row.setdefault("id", str(uuid.uuid4()))
            new_row.setdefault("created_at", "2026-12-26T09:00:00+00:00")
            new_row.setdefault("updated_at", "2026-12-26T09:00:00+00:00")
            rows.append(new_row)
            return [dict(new_row)] if prefer == "return=representation" else None

        if method == "PATCH":
            updated = []
            for r in rows:
                if self._matches(r, params):
                    r.update(payload or {})
                    r["updated_at"] = "2026-12-26T09:05:00+00:00"
                    updated.append(dict(r))
            return updated if prefer == "return=representation" else None

        return []

    def service_page(
        self,
        resource: str,
        *,
        params: dict[str, str],
        offset: int,
        limit: int,
    ):
        matched = self.service_request("GET", resource, params=params)
        return matched[offset : offset + limit], len(matched)

    def service_count(self, resource: str, *, params: dict[str, str] | None = None) -> int:
        return len(self.service_request("GET", resource, params=params or {}))

    def upload(self, *, bucket: str, path: str, content: bytes, content_type: str, upsert: bool = False):
        self.storage_uploads.append(
            {
                "bucket": bucket,
                "path": path,
                "size": len(content),
                "content_type": content_type,
            }
        )
        return {"Key": f"{bucket}/{path}"}


class ComplaintsApiTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.store = _InMemoryComplaintStore()

    def tearDown(self):
        app.dependency_overrides.clear()

    @contextmanager
    def _patched_store(self):
        with (
            patch(
                "app.services.complaint_service.supabase_service_request",
                side_effect=self.store.service_request,
            ),
            patch(
                "app.services.complaint_service.supabase_service_page",
                side_effect=self.store.service_page,
            ),
            patch(
                "app.services.complaint_service.supabase_storage_upload",
                side_effect=self.store.upload,
            ),
            patch(
                "app.services.complaint_service.supabase_storage_create_signed_url",
                return_value="https://signed.example.com/evidence.png",
            ),
            patch(
                "app.services.complaint_service.record_seller_audit",
            ),
            patch(
                "app.services.notification_service.supabase_service_request",
                side_effect=self.store.service_request,
            ),
            patch(
                "app.services.notification_service.supabase_service_count",
                side_effect=self.store.service_count,
            ),
        ):
            yield

    def test_full_complaint_lifecycle_authorization_internal_notes_and_close_guard(self):
        buyer = _user(BUYER_ID, UserRole.PEMBELI, "Budi")
        other_buyer = _user(OTHER_BUYER_ID, UserRole.PEMBELI, "Sari")
        seller = _user(SELLER_ID, UserRole.PENJUAL, "Toko Berkah")
        other_seller = _user(OTHER_SELLER_ID, UserRole.PENJUAL, "Toko Lain")

        with self._patched_store():
            # 1. Buyer creates complaint
            with _as_user(buyer):
                resp = self.client.post(
                    "/api/v1/pembeli/complaints",
                    json={
                        "order_id": ORDER_ID,
                        "category": "DAMAGED",
                        "title": "Kemasan kopi robek saat tiba",
                        "description": "Kemasan luar robek dan isi kopi tumpah sebagian.",
                    },
                )
            self.assertEqual(resp.status_code, 201)
            created = resp.json()
            self.assertEqual(created["status"], "OPEN")
            self.assertTrue(created["ticket_number"].startswith("CMP-"))

            # Duplicate active complaint on same order blocked
            with _as_user(buyer):
                dup = self.client.post(
                    "/api/v1/pembeli/complaints",
                    json={
                        "order_id": ORDER_ID,
                        "category": "DAMAGED",
                        "title": "Komplain ganda",
                        "description": "Mencoba membuat komplain kedua untuk pesanan sama.",
                    },
                )
            self.assertEqual(dup.status_code, 409)

            # 2. Authorization isolation: other buyer and other seller get 403
            with _as_user(other_buyer):
                r_other_buyer = self.client.get(f"/api/v1/pembeli/complaints/{COMPLAINT_ID}")
            self.assertEqual(r_other_buyer.status_code, 403)

            with _as_user(other_seller):
                r_other_seller = self.client.get(f"/api/v1/penjual/complaints/{COMPLAINT_ID}")
            self.assertEqual(r_other_seller.status_code, 403)

            # 3. Seller replies -> status moves to WAITING_BUYER
            with _as_user(seller):
                s_reply = self.client.post(
                    f"/api/v1/penjual/complaints/{COMPLAINT_ID}/messages",
                    json={"body": "Maaf atas kendalanya, kami cek foto kemasan dulu ya."},
                )
            self.assertEqual(s_reply.status_code, 201)
            self.assertEqual(self.store.complaints[0]["status"], "WAITING_BUYER")

            # 4. Seller proposes resolution
            with _as_user(seller):
                prop = self.client.post(
                    f"/api/v1/penjual/complaints/{COMPLAINT_ID}/propose-resolution",
                    json={
                        "resolution_type": "RESHIP",
                        "note": "Kami kirim ulang 1 bungkus kopi baru hari ini.",
                    },
                )
            self.assertEqual(prop.status_code, 200)
            self.assertEqual(prop.json()["proposal_status"], "PROPOSED")

            # 5. Buyer rejects proposal with escalation -> UNDER_REVIEW
            with _as_user(buyer):
                rej = self.client.post(
                    f"/api/v1/pembeli/complaints/{COMPLAINT_ID}/proposal-response",
                    json={
                        "action": "reject",
                        "note": "Saya minta refund saja karena acara sudah lewat.",
                        "escalate_to_admin": True,
                    },
                )
            self.assertEqual(rej.status_code, 200)
            self.assertEqual(rej.json()["status"], "UNDER_REVIEW")

            # 6. Superadmin adds internal note -> hidden from buyer & seller
            admin_headers = {"Authorization": "Bearer admin-jwt"}
            with _as_admin():
                internal = self.client.post(
                    f"/api/v1/admin/complaints/{COMPLAINT_ID}/messages",
                    headers=admin_headers,
                    json={
                        "body": "Catatan internal: cek riwayat kurir sebelum putuskan refund.",
                        "is_internal": True,
                    },
                )
            self.assertEqual(internal.status_code, 201)

            with _as_user(buyer):
                buyer_detail = self.client.get(f"/api/v1/pembeli/complaints/{COMPLAINT_ID}").json()
            with _as_user(seller):
                seller_detail = self.client.get(f"/api/v1/penjual/complaints/{COMPLAINT_ID}").json()
            with _as_admin():
                admin_detail = self.client.get(
                    f"/api/v1/admin/complaints/{COMPLAINT_ID}",
                    headers=admin_headers,
                ).json()

            self.assertFalse(any(m["is_internal"] for m in buyer_detail["messages"]))
            self.assertFalse(any(m["is_internal"] for m in seller_detail["messages"]))
            self.assertTrue(any(m["is_internal"] for m in admin_detail["messages"]))
            self.assertFalse(
                any(e["event_type"] == "INTERNAL_NOTE_ADDED" for e in buyer_detail["events"])
            )

            # 7. Superadmin decides and closes complaint
            with _as_admin():
                decision = self.client.post(
                    f"/api/v1/admin/complaints/{COMPLAINT_ID}/decision",
                    headers=admin_headers,
                    json={
                        "decision_status": "RESOLVED",
                        "resolution_type": "REFUND",
                        "decision_note": "Bukti kerusakan valid, dana dikembalikan ke pembeli.",
                        "close_immediately": True,
                    },
                )
            self.assertEqual(decision.status_code, 200)
            self.assertEqual(decision.json()["status"], "CLOSED")
            self.assertEqual(decision.json()["decision_resolution_type"], "REFUND")

            # 8. Closed complaint blocks buyer & seller replies
            with _as_user(buyer):
                blocked_reply = self.client.post(
                    f"/api/v1/pembeli/complaints/{COMPLAINT_ID}/messages",
                    json={"body": "Apakah masih bisa dibalas?"},
                )
            self.assertEqual(blocked_reply.status_code, 409)

            # 9. Superadmin reopens complaint -> buyer can reply again
            with _as_admin():
                reopened = self.client.post(
                    f"/api/v1/admin/complaints/{COMPLAINT_ID}/reopen",
                    headers=admin_headers,
                    json={"note": "Pembeli melampirkan data tambahan untuk verifikasi."},
                )
            self.assertEqual(reopened.status_code, 200)
            self.assertEqual(reopened.json()["status"], "UNDER_REVIEW")
            self.assertEqual(reopened.json()["reopened_count"], 1)

            with _as_user(buyer):
                after_reopen = self.client.post(
                    f"/api/v1/pembeli/complaints/{COMPLAINT_ID}/messages",
                    json={"body": "Terima kasih sudah dibuka kembali."},
                )
            self.assertEqual(after_reopen.status_code, 201)

            # 10. Notifications created & readable
            with _as_user(seller):
                notif_resp = self.client.get("/api/v1/notifications")
            self.assertEqual(notif_resp.status_code, 200)
            notif_data = notif_resp.json()
            self.assertGreater(notif_data["unread_count"], 0)
            first_id = notif_data["items"][0]["id"]
            with _as_user(seller):
                read_resp = self.client.post(f"/api/v1/notifications/{first_id}/read")
            self.assertEqual(read_resp.status_code, 200)
            self.assertTrue(read_resp.json()["is_read"])

    def test_attachment_validation_and_moderation(self):
        buyer = _user(BUYER_ID, UserRole.PEMBELI, "Budi")
        self.store.complaints.append(
            {
                "id": COMPLAINT_ID,
                "ticket_number": "CMP-20261226-AAAAAA",
                "order_id": ORDER_ID,
                "buyer_id": BUYER_ID,
                "seller_id": SELLER_ID,
                "category": "DAMAGED",
                "title": "Rusak",
                "description": "Barang pecah saat diterima.",
                "status": "OPEN",
                "proposal_status": "NONE",
                "reopened_count": 0,
            }
        )

        with self._patched_store():
            # Valid PNG upload
            png_bytes = b"\x89PNG\r\n\x1a\n" + b"0" * 64
            with _as_user(buyer):
                ok = self.client.post(
                    f"/api/v1/pembeli/complaints/{COMPLAINT_ID}/attachments",
                    files={"file": ("bukti.png", png_bytes, "image/png")},
                )
            self.assertEqual(ok.status_code, 201)
            self.assertEqual(ok.json()["signed_url"], "https://signed.example.com/evidence.png")

            # Spoofed extension / bad bytes rejected
            with _as_user(buyer):
                bad = self.client.post(
                    f"/api/v1/pembeli/complaints/{COMPLAINT_ID}/attachments",
                    files={"file": ("fake.png", b"not-a-png", "image/png")},
                )
            self.assertEqual(bad.status_code, 400)

            # Oversized (> 5MB) rejected
            big_png = b"\x89PNG\r\n\x1a\n" + (b"0" * (5 * 1024 * 1024 + 1))
            with _as_user(buyer):
                too_big = self.client.post(
                    f"/api/v1/pembeli/complaints/{COMPLAINT_ID}/attachments",
                    files={"file": ("big.png", big_png, "image/png")},
                )
            self.assertEqual(too_big.status_code, 413)

            # Superadmin removes attachment -> hidden from buyer
            with _as_admin():
                mod = self.client.patch(
                    f"/api/v1/admin/complaints/{COMPLAINT_ID}/attachments/{ATT_ID}/moderate",
                    headers={"Authorization": "Bearer admin-jwt"},
                    json={"moderation_status": "REMOVED", "note": "Gambar tidak relevan"},
                )
            self.assertEqual(mod.status_code, 200)
            with _as_user(buyer):
                detail = self.client.get(f"/api/v1/pembeli/complaints/{COMPLAINT_ID}").json()
            self.assertEqual(len(detail["attachments"]), 0)
