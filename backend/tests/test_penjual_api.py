import unittest
from contextlib import contextmanager
from datetime import datetime, timezone
from unittest.mock import patch
from uuid import UUID

from fastapi.testclient import TestClient

from app.api.deps import get_current_user
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError
from app.main import app
from app.models.user import User
from app.services.seller_statistics import aggregate_store_statistics


SELLER_ID = "11111111-1111-4111-8111-111111111111"
BUYER_ID = "33333333-3333-4333-8333-333333333333"


def _seller_user(token: str = "seller-jwt") -> User:
    return User(
        id=UUID(SELLER_ID),
        name="Toko Maju",
        email="seller@example.com",
        role=UserRole.PENJUAL,
        access_token=token,
    )


@contextmanager
def _override_seller(user: User | None = None):
    app.dependency_overrides[get_current_user] = lambda: (user or _seller_user())
    try:
        yield
    finally:
        app.dependency_overrides.pop(get_current_user, None)


class PenjualApiTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)

    def tearDown(self):
        app.dependency_overrides.clear()

    def test_requires_penjual_role_and_supports_is_seller_profile_flags(self):
        with patch(
            "app.api.deps.supabase_request",
            side_effect=[
                {"id": BUYER_ID, "email": "buyer@example.com"},
                [
                    {
                        "id": BUYER_ID,
                        "full_name": "Pembeli",
                        "email": "buyer@example.com",
                        "is_buyer": True,
                        "is_seller": False,
                        "is_superadmin": False,
                        "account_status": "ACTIVE",
                    }
                ],
            ],
        ):
            buyer_resp = self.client.get(
                "/api/v1/penjual/products",
                headers={"Authorization": "Bearer buyer-token"},
            )
        self.assertEqual(buyer_resp.status_code, 403)

        with patch(
            "app.api.deps.supabase_request",
            side_effect=[
                {"id": SELLER_ID, "email": "seller@example.com"},
                [
                    {
                        "id": SELLER_ID,
                        "full_name": "Toko Suspended",
                        "email": "seller@example.com",
                        "is_buyer": False,
                        "is_seller": True,
                        "is_superadmin": False,
                        "account_status": "SUSPENDED",
                    }
                ],
            ],
        ):
            suspended_resp = self.client.get(
                "/api/v1/penjual/products",
                headers={"Authorization": "Bearer seller-token"},
            )
        self.assertEqual(suspended_resp.status_code, 403)

        with (
            patch(
                "app.api.deps.supabase_request",
                side_effect=[
                    {"id": SELLER_ID, "email": "seller@example.com"},
                    [
                        {
                            "id": SELLER_ID,
                            "full_name": "Toko Maju",
                            "email": "seller@example.com",
                            "is_buyer": False,
                            "is_seller": True,
                            "is_superadmin": False,
                            "account_status": "ACTIVE",
                        }
                    ],
                ],
            ),
            patch("app.api.v1.penjual.supabase_request", return_value=[]) as mock_prod,
        ):
            ok_resp = self.client.get(
                "/api/v1/penjual/products",
                headers={"Authorization": "Bearer seller-token"},
            )
        self.assertEqual(ok_resp.status_code, 200)
        self.assertEqual(mock_prod.call_args.kwargs["access_token"], "seller-token")
        self.assertEqual(
            mock_prod.call_args.kwargs["params"]["seller_id"],
            f"eq.{SELLER_ID}",
        )

    def test_products_crud_scoped_to_seller_with_audit_and_column_fallback(self):
        with (
            _override_seller(),
            patch("app.api.v1.penjual.record_seller_audit") as mock_audit,
        ):
            # Test column fallback on list
            with patch(
                "app.api.v1.penjual.supabase_request",
                side_effect=[
                    SupabaseAPIError(
                        400,
                        {"code": "42703", "message": "column category does not exist"},
                    ),
                    [
                        {
                            "id": 10,
                            "seller_id": SELLER_ID,
                            "name": "Beras Organik",
                            "description": "5kg",
                            "price": 75000,
                            "stock": 12,
                        }
                    ],
                ],
            ) as mock_req:
                list_resp = self.client.get(
                    "/api/v1/penjual/products",
                    headers={"Authorization": "Bearer seller-jwt"},
                )
            self.assertEqual(list_resp.status_code, 200)
            self.assertEqual(list_resp.json()[0]["name"], "Beras Organik")
            self.assertEqual(
                mock_req.call_args_list[1].kwargs["params"]["select"],
                "id,seller_id,name,description,price,stock",
            )

            # Create product + audit log
            with (
                patch(
                    "app.api.v1.penjual._resolve_seller_business_id",
                    return_value="44444444-4444-4444-8444-444444444444",
                ),
                patch(
                    "app.api.v1.penjual.supabase_request",
                    return_value=[
                        {
                            "id": 11,
                            "seller_id": SELLER_ID,
                            "name": "Ikan Teri",
                            "description": "Segar",
                            "price": 45000,
                            "stock": 20,
                            "category": "Perikanan",
                            "location": "Bangka",
                            "is_active": True,
                        }
                    ],
                ) as mock_create,
            ):
                create_resp = self.client.post(
                    "/api/v1/penjual/products",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={
                        "name": "Ikan Teri",
                        "description": "Segar",
                        "price": 45000,
                        "stock": 20,
                        "category": "Perikanan",
                        "location": "Bangka",
                    },
                )
            self.assertEqual(create_resp.status_code, 201)
            self.assertEqual(
                mock_create.call_args.kwargs["payload"]["seller_id"],
                SELLER_ID,
            )
            mock_audit.assert_called_with(
                access_token="seller-jwt",
                seller_id=SELLER_ID,
                action="product_created",
                entity_type="product",
                entity_id=11,
                metadata={"name": "Ikan Teri", "price": 45000},
            )

            # Cross-seller update returns 404 when RLS/seller_id filter returns empty
            with patch("app.api.v1.penjual.supabase_request", return_value=[]):
                other_patch = self.client.patch(
                    "/api/v1/penjual/products/999",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={"price": 50000},
                )
            self.assertEqual(other_patch.status_code, 404)

            # Delete owned product + audit log
            with patch(
                "app.api.v1.penjual.supabase_request",
                return_value=[{"id": 11, "name": "Ikan Teri"}],
            ) as mock_del:
                del_resp = self.client.delete(
                    "/api/v1/penjual/products/11",
                    headers={"Authorization": "Bearer seller-jwt"},
                )
            self.assertEqual(del_resp.status_code, 200)
            self.assertEqual(del_resp.json(), {"deleted_id": "11"})
            self.assertEqual(
                mock_del.call_args.kwargs["params"]["seller_id"],
                f"eq.{SELLER_ID}",
            )

    def test_orders_list_and_status_lifecycle_validation(self):
        with (
            _override_seller(),
            patch("app.api.v1.penjual.record_seller_audit") as mock_audit,
        ):
            # List orders attaches items scoped to seller
            with patch(
                "app.api.v1.penjual.supabase_request",
                side_effect=[
                    [
                        {
                            "id": 101,
                            "buyer_id": BUYER_ID,
                            "seller_id": SELLER_ID,
                            "buyer_name": "Budi",
                            "status": "pending",
                            "total": 90000,
                        }
                    ],
                    [
                        {
                            "id": 1,
                            "order_id": 101,
                            "product_id": 11,
                            "product_name": "Ikan Teri",
                            "unit_price": 45000,
                            "quantity": 2,
                            "subtotal": 90000,
                        }
                    ],
                ],
            ) as mock_req:
                list_resp = self.client.get(
                    "/api/v1/penjual/orders?status=pending",
                    headers={"Authorization": "Bearer seller-jwt"},
                )
            self.assertEqual(list_resp.status_code, 200)
            self.assertEqual(len(list_resp.json()[0]["items"]), 1)
            self.assertEqual(
                mock_req.call_args_list[0].kwargs["params"]["seller_id"],
                f"eq.{SELLER_ID}",
            )

            # Invalid status transition pending -> completed
            with patch(
                "app.api.v1.penjual.supabase_request",
                return_value=[{"id": 101, "status": "pending", "seller_id": SELLER_ID}],
            ):
                bad_transition = self.client.patch(
                    "/api/v1/penjual/orders/101/status",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={"status": "completed"},
                )
            self.assertEqual(bad_transition.status_code, 400)

            # Shipping requires tracking number >= 4 chars
            missing_resi = self.client.patch(
                "/api/v1/penjual/orders/101/status",
                headers={"Authorization": "Bearer seller-jwt"},
                json={"status": "shipped", "courier": "JNE"},
            )
            self.assertEqual(missing_resi.status_code, 422)

            # Valid transition processing -> shipped
            with patch(
                "app.api.v1.penjual.supabase_request",
                side_effect=[
                    [{"id": 101, "status": "processing", "seller_id": SELLER_ID}],
                    [
                        {
                            "id": 101,
                            "buyer_id": BUYER_ID,
                            "seller_id": SELLER_ID,
                            "status": "shipped",
                            "total": 90000,
                            "courier": "JNE",
                            "tracking_number": "JNE123456",
                        }
                    ],
                    [],
                ],
            ):
                ship_resp = self.client.patch(
                    "/api/v1/penjual/orders/101/status",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={
                        "status": "shipped",
                        "courier": "JNE",
                        "tracking_number": "JNE123456",
                    },
                )
            self.assertEqual(ship_resp.status_code, 200)
            self.assertEqual(ship_resp.json()["tracking_number"], "JNE123456")
            mock_audit.assert_called_once()

    def test_active_offers_negotiation_workflow_and_ownership_checks(self):
        with (
            _override_seller(),
            patch("app.api.v1.penjual.record_seller_audit") as mock_audit,
        ):
            # Rejects creating offer with product owned by another seller
            with patch(
                "app.api.v1.penjual.supabase_request",
                side_effect=[
                    [
                        {
                            "id": "req-1",
                            "product_name": "Kopi Robusta",
                            "budget": 100000,
                            "location": "Palembang",
                            "status": "OPEN",
                        }
                    ],
                    [],
                ],
            ):
                bad_prod_offer = self.client.post(
                    "/api/v1/penjual/offers",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={
                        "request_id": "req-1",
                        "product_id": "99",
                        "offered_price": 95000,
                        "offered_quantity": 2,
                        "message": "Siap kirim",
                    },
                )
            self.assertEqual(bad_prod_offer.status_code, 404)

            # Successful offer creation + audit log
            with patch(
                "app.api.v1.penjual.supabase_request",
                side_effect=[
                    [
                        {
                            "id": "req-1",
                            "product_name": "Kopi Robusta",
                            "budget": 100000,
                            "location": "Palembang",
                            "status": "OPEN",
                        }
                    ],
                    [{"id": 5, "name": "Kopi Robusta Asli", "seller_id": SELLER_ID}],
                    [
                        {
                            "id": "offer-1",
                            "request_id": "req-1",
                            "seller_id": SELLER_ID,
                            "product_id": 5,
                            "offered_price": 95000,
                            "offered_quantity": 2,
                            "message": "Siap kirim",
                            "status": "PENDING",
                        }
                    ],
                ],
            ):
                ok_offer = self.client.post(
                    "/api/v1/penjual/offers",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={
                        "request_id": "req-1",
                        "product_id": "5",
                        "offered_price": 95000,
                        "offered_quantity": 2,
                        "message": "Siap kirim",
                        "valid_minutes": 5,
                    },
                )
            self.assertEqual(ok_offer.status_code, 201)
            self.assertEqual(ok_offer.json()["product_name"], "Kopi Robusta Asli")
            mock_audit.assert_called_once()

            # Withdraw own pending offer
            with patch(
                "app.api.v1.penjual.supabase_request",
                side_effect=[
                    [{"id": "offer-1", "status": "PENDING", "seller_id": SELLER_ID}],
                    [
                        {
                            "id": "offer-1",
                            "request_id": "req-1",
                            "seller_id": SELLER_ID,
                            "offered_price": 95000,
                            "offered_quantity": 2,
                            "message": "Siap kirim",
                            "status": "WITHDRAWN",
                        }
                    ],
                ],
            ):
                withdraw_resp = self.client.patch(
                    "/api/v1/penjual/offers/offer-1",
                    headers={"Authorization": "Bearer seller-jwt"},
                    json={"status": "WITHDRAWN"},
                )
            self.assertEqual(withdraw_resp.status_code, 200)
            self.assertEqual(withdraw_resp.json()["status"], "WITHDRAWN")

    def test_store_statistics_aggregation_and_audit_logs_endpoint(self):
        now = datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc)
        stats = aggregate_store_statistics(
            products=[
                {"id": 1, "stock": 10, "is_active": True},
                {"id": 2, "stock": 0, "is_active": True},
                {"id": 3, "stock": 3, "is_active": False},
            ],
            orders=[
                {
                    "id": 1,
                    "status": "completed",
                    "total": 150000,
                    "created_at": "2026-12-21T10:00:00Z",
                },
                {
                    "id": 2,
                    "status": "pending",
                    "total": 50000,
                    "created_at": "2026-12-22T09:00:00Z",
                },
                {
                    "id": 3,
                    "status": "cancelled",
                    "total": 200000,
                    "created_at": "2026-12-20T09:00:00Z",
                },
            ],
            order_items=[
                {
                    "order_id": 1,
                    "product_id": 1,
                    "product_name": "Kopi",
                    "quantity": 3,
                    "subtotal": 150000,
                },
                {
                    "order_id": 3,
                    "product_id": 2,
                    "product_name": "Teh Batal",
                    "quantity": 10,
                    "subtotal": 200000,
                },
            ],
            active_offers_count=2,
            period_days=30,
            now=now,
        )
        self.assertEqual(stats["total_products"], 3)
        self.assertEqual(stats["active_products"], 2)
        self.assertEqual(stats["out_of_stock_products"], 1)
        self.assertEqual(stats["low_stock_products"], 2)
        self.assertEqual(stats["total_revenue"], 150000)
        self.assertEqual(stats["pending_revenue"], 50000)
        self.assertEqual(stats["completion_rate"], 33.3)
        self.assertEqual(len(stats["top_products"]), 1)
        self.assertEqual(stats["top_products"][0]["product_name"], "Kopi")
        self.assertEqual(
            stats["daily_sales"],
            [{"date": "2026-12-21", "orders_count": 1, "revenue": 150000}],
        )

        with (
            _override_seller(),
            patch(
                "app.api.v1.penjual.supabase_request",
                return_value=[
                    {
                        "id": "audit-1",
                        "seller_id": SELLER_ID,
                        "actor_id": SELLER_ID,
                        "action": "product_created",
                        "entity_type": "product",
                        "entity_id": "11",
                        "metadata": {"name": "Ikan Teri"},
                        "created_at": "2026-12-22T10:00:00Z",
                    }
                ],
            ) as mock_logs,
        ):
            logs_resp = self.client.get(
                "/api/v1/penjual/audit-logs",
                headers={"Authorization": "Bearer seller-jwt"},
            )
        self.assertEqual(logs_resp.status_code, 200)
        self.assertEqual(logs_resp.json()[0]["action"], "product_created")
        self.assertEqual(
            mock_logs.call_args.kwargs["params"]["seller_id"],
            f"eq.{SELLER_ID}",
        )


if __name__ == "__main__":
    unittest.main()
