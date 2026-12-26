import unittest
from unittest.mock import patch

import httpx
from fastapi.testclient import TestClient

from app.main import app
from app.core.config import settings
from app.core.supabase_auth import (
    SupabaseAuthError,
    verify_superadmin_access_token,
)
from app.db.supabase import SupabaseAPIError


class SupabaseAuthTests(unittest.TestCase):
    def setUp(self):
        self.original_url = settings.supabase_url
        self.original_key = settings.supabase_publishable_key
        settings.supabase_url = "https://example.supabase.co"
        settings.supabase_publishable_key = "test-publishable-key"

    def tearDown(self):
        settings.supabase_url = self.original_url
        settings.supabase_publishable_key = self.original_key

    @patch("app.core.supabase_auth.httpx.get")
    def test_accepts_active_superadmin_from_app_metadata(self, mock_get):
        mock_get.return_value = httpx.Response(
            200,
            json={
                "id": "user-uuid",
                "email": "admin@example.com",
                "app_metadata": {"role": "superadmin", "status": "active"},
                "user_metadata": {"role": "superadmin"},
            },
        )

        result = verify_superadmin_access_token("access-token")

        self.assertEqual(
            result,
            {
                "user_id": "user-uuid",
                "email": "admin@example.com",
                "role": "superadmin",
            },
        )
        self.assertEqual(
            mock_get.call_args.kwargs["headers"]["Authorization"],
            "Bearer access-token",
        )

    @patch("app.core.supabase_auth.httpx.get")
    def test_rejects_role_in_user_metadata(self, mock_get):
        mock_get.return_value = httpx.Response(
            200,
            json={
                "id": "user-uuid",
                "email": "user@example.com",
                "app_metadata": {"status": "active"},
                "user_metadata": {"role": "superadmin"},
            },
        )

        with self.assertRaises(SupabaseAuthError) as error:
            verify_superadmin_access_token("access-token")

        self.assertEqual(error.exception.status_code, 403)

    @patch("app.core.supabase_auth.httpx.get")
    def test_rejects_inactive_superadmin(self, mock_get):
        mock_get.return_value = httpx.Response(
            200,
            json={
                "id": "user-uuid",
                "email": "admin@example.com",
                "app_metadata": {"role": "superadmin", "status": "disabled"},
            },
        )

        with self.assertRaises(SupabaseAuthError) as error:
            verify_superadmin_access_token("access-token")

        self.assertEqual(error.exception.status_code, 403)

    @patch("app.core.supabase_auth.httpx.get")
    def test_maps_invalid_supabase_session_to_unauthorized(self, mock_get):
        mock_get.return_value = httpx.Response(401)

        with self.assertRaises(SupabaseAuthError) as error:
            verify_superadmin_access_token("expired-token")

        self.assertEqual(error.exception.status_code, 401)

    @patch("app.core.supabase_auth.httpx.get")
    def test_maps_supabase_invalid_jwt_403_to_unauthorized(self, mock_get):
        mock_get.return_value = httpx.Response(
            403,
            json={"msg": "invalid JWT"},
        )

        with self.assertRaises(SupabaseAuthError) as error:
            verify_superadmin_access_token("malformed-token")

        self.assertEqual(error.exception.status_code, 401)

    @patch("app.api.v1.auth.verify_superadmin_access_token")
    def test_admin_verify_endpoint_returns_verified_identity(self, mock_verify):
        mock_verify.return_value = {
            "user_id": "user-uuid",
            "email": "admin@example.com",
            "role": "superadmin",
        }

        response = TestClient(app).get(
            "/api/v1/auth/admin/verify",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["role"], "superadmin")
        mock_verify.assert_called_once_with("admin-token")

    @patch("app.api.v1.auth.verify_superadmin_access_token")
    def test_admin_verify_endpoint_rejects_non_admin(self, mock_verify):
        mock_verify.side_effect = SupabaseAuthError(
            403,
            "Akun tidak memiliki role superadmin aktif.",
        )

        response = TestClient(app).get(
            "/api/v1/auth/admin/verify",
            headers={"Authorization": "Bearer user-token"},
        )

        self.assertEqual(response.status_code, 403)
        self.assertEqual(
            response.json()["detail"],
            "Akun tidak memiliki role superadmin aktif.",
        )

    def test_flutter_web_origin_is_allowed_by_cors(self):
        response = TestClient(app).options(
            "/api/v1/auth/admin/verify",
            headers={
                "Origin": "http://localhost:5173",
                "Access-Control-Request-Method": "GET",
                "Access-Control-Request-Headers": "authorization",
            },
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.headers["access-control-allow-origin"],
            "http://localhost:5173",
        )

    def test_flutter_web_dynamic_localhost_port_is_allowed_by_cors(self):
        response = TestClient(app).options(
            "/api/v1/auth/admin/verify",
            headers={
                "Origin": "http://localhost:52244",
                "Access-Control-Request-Method": "GET",
                "Access-Control-Request-Headers": "authorization",
            },
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.headers["access-control-allow-origin"],
            "http://localhost:52244",
        )

    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "user-uuid",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_dashboard_returns_live_metrics_and_trend(
        self,
        mock_verify,
    ):
        with patch(
            "app.api.v1.admin._service_request",
            return_value={
                "users_total": 1,
                "buyers_total": 2,
                "sellers_total": 3,
                "products_total": 4,
                "products_in_stock": 3,
                "products_out_of_stock": 1,
                "orders_total": 5,
                "orders_today": 6,
                "orders_pending": 7,
                "orders_completed": 8,
                "orders_cancelled": 9,
                "trend": [
                    {
                        "date": f"2026-12-{day:02}",
                        "users": day,
                        "products": day + 1,
                        "orders": day + 2,
                    }
                    for day in range(19, 26)
                ],
            },
        ) as mock_summary:
            with patch("app.api.v1.admin.settings.gemini_api_key", "test-key"):
                response = TestClient(app).get(
                    "/api/v1/admin/dashboard",
                    headers={"Authorization": "Bearer admin-token"},
                )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.json()["metrics"],
            {
                "users_total": 1,
                "buyers_total": 2,
                "sellers_total": 3,
                "products_total": 4,
                "products_in_stock": 3,
                "products_out_of_stock": 1,
                "orders_total": 5,
                "orders_today": 6,
                "orders_pending": 7,
                "orders_completed": 8,
                "orders_cancelled": 9,
            },
        )
        self.assertEqual(len(response.json()["trend"]), 7)
        self.assertEqual(
            response.json()["trend"][0],
            {
                "date": "2026-12-19",
                "users": 19,
                "products": 20,
                "orders": 21,
            },
        )
        self.assertEqual(
            response.json()["system"]["ai"],
            {
                "provider": "Gemini",
                "status": "configured",
                "model": settings.gemini_model,
            },
        )
        self.assertEqual(response.json()["unavailable"], [])
        mock_summary.assert_called_once_with(
            "POST",
            "rest/v1/rpc/admin_dashboard_summary",
            payload={},
        )
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_request",
        return_value={"users_total": "invalid"},
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "user-uuid",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_dashboard_rejects_invalid_aggregate_response(
        self,
        _mock_verify,
        _mock_summary,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/dashboard",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 502)

    @patch(
        "app.api.v1.admin._service_request",
        return_value={
            "users_total": 1,
            "buyers_total": 1,
            "sellers_total": 0,
            "products_total": 0,
            "orders_total": 0,
            "orders_today": 0,
            "orders_pending": 0,
            "orders_completed": 0,
            "orders_cancelled": 0,
        },
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "user-uuid",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_dashboard_returns_legacy_metrics_when_migration_is_missing(
        self,
        _mock_verify,
        _mock_summary,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/dashboard",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["metrics"]["users_total"], 1)
        self.assertNotIn("products_in_stock", response.json()["metrics"])
        self.assertEqual(response.json()["trend"], [])
        self.assertEqual(
            response.json()["unavailable"], ["dashboard_metrics_migration"]
        )

    @patch(
        "app.api.v1.admin._profile_page_with_optional_avatar",
        return_value=(
            [
            {
                "id": "buyer-id",
                "full_name": "Buyer User",
                "email": "buyer@example.com",
                "phone": None,
                "avatar_url": None,
                "account_status": "ACTIVE",
                "is_buyer": True,
                "is_seller": False,
                "created_at": "2026-12-18T00:00:00Z",
            }
            ],
            1,
        ),
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_users_only_requests_buyer_or_seller_profiles(
        self,
        mock_verify,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/users",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["total"], 1)
        self.assertEqual(response.json()["items"][0]["is_buyer"], True)
        request_params = mock_page.call_args.kwargs["params"]
        self.assertEqual(request_params["is_superadmin"], "eq.false")
        self.assertEqual(
            request_params["or"],
            "(is_buyer.eq.true,is_seller.eq.true)",
        )
        self.assertEqual(
            request_params["select"],
            "id,full_name,email,phone,avatar_url,account_status,"
            "is_buyer,is_seller,created_at",
        )
        self.assertEqual(mock_page.call_args.kwargs["limit"], 15)
        self.assertEqual(mock_page.call_args.kwargs["offset"], 0)
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    @patch(
        "app.api.v1.admin._profile_request_with_optional_avatar",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "full_name": "Seller User",
                "name": "Seller User",
                "email": "seller@example.com",
                "phone": "08123456789",
                "avatar_url": None,
                "account_status": "ACTIVE",
                "is_buyer": False,
                "is_seller": True,
                "is_superadmin": False,
                "role": "penjual",
                "created_at": "2026-12-17T00:00:00Z",
                "updated_at": "2026-12-17T00:00:00Z",
            }
        ],
    )
    @patch("app.api.v1.admin._service_request")
    @patch("app.api.v1.admin._service_page")
    def test_admin_user_details_include_business_products_and_orders(
        self,
        mock_page,
        mock_request,
        _mock_profile,
        mock_verify,
    ):
        user_id = "97af2609-0f47-4e8e-9f22-ec42bc43a030"
        business_id = "f2f429e8-9335-4e97-9f86-5ae06f9bdc16"
        mock_request.side_effect = [
            [{"id": business_id, "owner_id": user_id, "name": "Toko Seller"}],
            [{"id": "application-id", "user_id": user_id, "status": "APPROVED"}],
        ]
        mock_page.side_effect = [
            ([{"id": "product-id", "business_id": business_id}], 1),
            ([{"id": "order-id", "business_id": business_id}], 1),
        ]

        response = TestClient(app).get(
            f"/api/v1/admin/users/{user_id}/details",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        details = response.json()
        self.assertEqual(details["profile"]["role"], "penjual")
        self.assertEqual(details["businesses"][0]["name"], "Toko Seller")
        self.assertEqual(details["products"]["items"][0]["id"], "product-id")
        self.assertEqual(details["products"]["total"], 1)
        self.assertEqual(details["orders"]["items"][0]["id"], "order-id")
        self.assertEqual(details["seller_applications"][0]["status"], "APPROVED")
        self.assertEqual(mock_page.call_count, 2)
        product_params = mock_page.call_args_list[0].kwargs["params"]
        order_params = mock_page.call_args_list[1].kwargs["params"]
        self.assertEqual(
            product_params["or"],
            f"(seller_id.eq.{user_id},business_id.in.({business_id}))",
        )
        self.assertEqual(order_params["or"], product_params["or"])
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    @patch(
        "app.api.v1.admin._profile_request_with_optional_avatar",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "full_name": "Buyer User",
                "email": "buyer@example.com",
                "is_buyer": True,
                "is_seller": False,
            }
        ],
    )
    @patch("app.api.v1.admin._service_request", side_effect=[[], []])
    @patch("app.api.v1.admin._service_page", side_effect=[([], 0), ([], 0)])
    def test_admin_user_details_handles_accounts_without_seller_data(
        self,
        mock_page,
        _mock_request,
        _mock_profile,
        _mock_verify,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030/details",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        details = response.json()
        self.assertEqual(details["businesses"], [])
        self.assertEqual(details["seller_applications"], [])
        self.assertEqual(details["products"]["items"], [])
        self.assertEqual(details["orders"]["items"], [])
        self.assertEqual(
            mock_page.call_args_list[0].kwargs["params"]["seller_id"],
            "eq.97af2609-0f47-4e8e-9f22-ec42bc43a030",
        )

    @patch(
        "app.api.v1.admin._service_page",
        return_value=(
            [
                {
                    "id": 7,
                    "name": "Beras",
                    "business_id": "business-id",
                    "category_id": "category-id",
                    "quality": "Premium",
                }
            ],
            1,
        ),
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_products_returns_all_columns_from_supabase(
        self,
        mock_verify,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/products?limit=10&offset=20",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["total"], 1)
        self.assertEqual(
            response.json()["columns"],
            ["id", "name", "business_id", "category_id", "quality"],
        )
        self.assertEqual(response.json()["items"][0]["quality"], "Premium")
        self.assertEqual(
            mock_page.call_args.args[0],
            "rest/v1/products",
        )
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["select"],
            "*",
        )
        self.assertEqual(mock_page.call_args.kwargs["limit"], 10)
        self.assertEqual(mock_page.call_args.kwargs["offset"], 20)
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_page",
        return_value=(
            [
                {
                    "id": "log-id",
                    "seller_id": "22222222-2222-4222-8222-222222222222",
                    "actor_id": "11111111-1111-4111-8111-111111111111",
                    "action": "product_created",
                    "entity_type": "product",
                    "entity_id": "product-id",
                    "metadata": {"name": "Beras", "price": 10000},
                    "created_at": "2026-12-25T12:00:00Z",
                }
            ],
            6,
        ),
    )
    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "11111111-1111-4111-8111-111111111111",
                "full_name": "Rezi",
                "email": "rezi@example.com",
            },
            {
                "id": "22222222-2222-4222-8222-222222222222",
                "full_name": "Seller Nusaniaga",
                "email": "seller@example.com",
            },
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_audit_logs_returns_all_columns_and_page_count(
        self,
        mock_verify,
        mock_profiles,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/audit-logs?limit=20&offset=0",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertEqual(payload["total"], 6)
        self.assertEqual(payload["items"][0]["actor_name"], "Rezi")
        self.assertEqual(payload["items"][0]["seller_name"], "Seller Nusaniaga")
        self.assertEqual(payload["columns"], [
            "id",
            "seller_id",
            "actor_id",
            "action",
            "entity_type",
            "entity_id",
            "metadata",
            "created_at",
        ])
        self.assertEqual(payload["items"][0]["metadata"]["name"], "Beras")
        self.assertEqual(
            mock_page.call_args.args[0],
            "rest/v1/seller_audit_logs",
        )
        self.assertEqual(mock_page.call_args.kwargs["params"]["select"], "*")
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["order"],
            "created_at.desc,id.desc",
        )
        self.assertEqual(mock_page.call_args.kwargs["limit"], 20)
        self.assertEqual(mock_page.call_args.kwargs["offset"], 0)
        self.assertEqual(
            mock_profiles.call_args.kwargs["params"]["select"],
            "id,full_name,email",
        )
        self.assertEqual(
            mock_profiles.call_args.kwargs["params"]["id"],
            "in.(11111111-1111-4111-8111-111111111111,"
            "22222222-2222-4222-8222-222222222222)",
        )
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_page",
        return_value=(
            [
                {
                    "id": "application-id",
                    "user_id": "22222222-2222-4222-8222-222222222222",
                    "business_name": "Toko Sample",
                    "business_category": "Perikanan",
                    "address": "Jl. Contoh",
                    "phone": "08123456789",
                    "description": "Usaha ikan",
                    "status": "PENDING",
                }
            ],
            1,
        ),
    )
    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "22222222-2222-4222-8222-222222222222",
                "full_name": "Seller Sample",
                "email": "seller@example.com",
            }
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_lists_seller_applications(
        self,
        mock_verify,
        mock_profiles,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/seller-applications?limit=10&offset=20",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["total"], 1)
        self.assertEqual(
            response.json()["items"][0]["business_name"],
            "Toko Sample",
        )
        self.assertEqual(
            response.json()["items"][0]["applicant_name"],
            "Seller Sample",
        )
        self.assertEqual(
            mock_page.call_args.args[0],
            "rest/v1/seller_applications",
        )
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["select"],
            "*",
        )
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["order"],
            "created_at.desc,id.desc",
        )
        self.assertEqual(mock_page.call_args.kwargs["limit"], 10)
        self.assertEqual(mock_page.call_args.kwargs["offset"], 20)
        self.assertEqual(
            mock_profiles.call_args.kwargs["params"]["select"],
            "id,full_name,email",
        )
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_request",
        return_value={
            "application_id": "11111111-1111-4111-8111-111111111111",
            "user_id": "22222222-2222-4222-8222-222222222222",
            "status": "APPROVED",
        },
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_approve_seller_application(
        self,
        mock_verify,
        mock_service_request,
    ):
        response = TestClient(app).post(
            "/api/v1/admin/seller-applications/"
            "11111111-1111-4111-8111-111111111111/review",
            headers={"Authorization": "Bearer admin-token"},
            json={"decision": "approve"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "APPROVED")
        self.assertEqual(
            mock_service_request.call_args.args,
            ("POST", "rest/v1/rpc/review_seller_application"),
        )
        self.assertEqual(
            mock_service_request.call_args.kwargs["payload"],
            {
                "p_application_id": "11111111-1111-4111-8111-111111111111",
                "p_decision": "approve",
                "p_reviewed_by": "admin-id",
            },
        )
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_request",
        return_value=[{"id": "11111111-1111-4111-8111-111111111111"}],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_delete_one_seller_application(
        self,
        mock_verify,
        mock_service_request,
    ):
        response = TestClient(app).delete(
            "/api/v1/admin/seller-applications/"
            "11111111-1111-4111-8111-111111111111",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.json(),
            {"deleted_id": "11111111-1111-4111-8111-111111111111"},
        )
        self.assertEqual(
            mock_service_request.call_args.args,
            ("DELETE", "rest/v1/seller_applications"),
        )
        self.assertEqual(
            mock_service_request.call_args.kwargs["prefer"],
            "return=representation",
        )
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {"id": "11111111-1111-4111-8111-111111111111"},
            {"id": "22222222-2222-4222-8222-222222222222"},
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_bulk_delete_seller_applications(
        self,
        mock_verify,
        mock_service_request,
    ):
        application_ids = [
            "11111111-1111-4111-8111-111111111111",
            "22222222-2222-4222-8222-222222222222",
        ]
        response = TestClient(app).post(
            "/api/v1/admin/seller-applications/bulk-delete",
            headers={"Authorization": "Bearer admin-token"},
            json={"application_ids": application_ids},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"deleted_ids": application_ids})
        self.assertEqual(
            mock_service_request.call_args.kwargs["params"]["id"],
            f"in.({','.join(application_ids)})",
        )
        mock_verify.assert_called_once_with("admin-token")

    @patch(
        "app.api.v1.admin._service_request",
        return_value=[{"id": "11111111-1111-4111-8111-111111111111"}],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_reports_partial_bulk_seller_application_deletion(
        self,
        _mock_verify,
        _mock_service_request,
    ):
        response = TestClient(app).post(
            "/api/v1/admin/seller-applications/bulk-delete",
            headers={"Authorization": "Bearer admin-token"},
            json={
                "application_ids": [
                    "11111111-1111-4111-8111-111111111111",
                    "22222222-2222-4222-8222-222222222222",
                ]
            },
        )

        self.assertEqual(response.status_code, 207)
        self.assertEqual(
            response.json()["detail"]["deleted_ids"],
            ["11111111-1111-4111-8111-111111111111"],
        )
        self.assertEqual(
            response.json()["detail"]["missing_ids"],
            ["22222222-2222-4222-8222-222222222222"],
        )

    @patch(
        "app.api.v1.admin._service_page",
        side_effect=SupabaseAPIError(
            400,
            {"message": "column seller_applications.status does not exist"},
        ),
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_debug_response_includes_supabase_error_reason(
        self,
        _mock_verify,
        _mock_page,
    ):
        original_debug = settings.debug
        settings.debug = True
        try:
            response = TestClient(app).get(
                "/api/v1/admin/seller-applications",
                headers={"Authorization": "Bearer admin-token"},
            )
        finally:
            settings.debug = original_debug

        self.assertEqual(response.status_code, 502)
        self.assertEqual(
            response.json()["detail"],
            "column seller_applications.status does not exist",
        )

    @patch(
        "app.api.v1.admin._profile_page_with_optional_avatar",
        return_value=([], 0),
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_users_can_filter_sellers(
        self,
        _mock_verify,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/users?role=seller",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            mock_page.call_args.kwargs["params"],
            {
                "select": (
                    "id,full_name,email,phone,avatar_url,account_status,"
                    "is_buyer,is_seller,created_at"
                ),
                "is_superadmin": "eq.false",
                "is_seller": "eq.true",
                "order": "created_at.desc",
            },
        )

    @patch(
        "app.api.v1.admin._profile_page_with_optional_avatar",
        return_value=([], 0),
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_users_searches_name_and_email(
        self,
        _mock_verify,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/users?role=buyer&search=anisa",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        expected_search = "(full_name.ilike.*anisa*,email.ilike.*anisa*)"
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["or"],
            expected_search,
        )

    @patch(
        "app.api.v1.admin._profile_page_with_optional_avatar",
        return_value=(
            [
                {
                    "id": "buyer-id",
                    "full_name": "Buyer User",
                    "email": "buyer@example.com",
                    "phone": "08123456789",
                    "account_status": "ACTIVE",
                    "is_buyer": True,
                    "is_seller": False,
                    "created_at": "2026-12-17T00:00:00Z",
                }
            ],
            1,
        ),
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_users_filters_by_joined_date(
        self,
        _mock_verify,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/users?created_after=2026-12-10T12:00:00Z",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        expected_filter = "gte.2026-12-10T12:00:00+00:00"
        self.assertEqual(
            mock_page.call_args.kwargs["params"]["created_at"],
            expected_filter,
        )

    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "buyer-id",
                "full_name": "Buyer User",
                "email": "buyer@example.com",
                "phone": "08123456789",
                "account_status": "ACTIVE",
                "is_buyer": True,
                "is_seller": False,
                "created_at": "2026-12-17T00:00:00Z",
            }
        ],
    )
    @patch("app.api.v1.admin._service_count", return_value=1)
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_export_user_list_as_all_supported_formats(
        self,
        _mock_verify,
        _mock_count,
        mock_request,
    ):
        client = TestClient(app)
        for file_format, content_type, signature in (
            ("csv", "text/csv", b"\xef\xbb\xbfID"),
            ("pdf", "application/pdf", b"%PDF"),
            (
                "docx",
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                b"PK",
            ),
        ):
            response = client.get(
                f"/api/v1/admin/users/export?format={file_format}&role=buyer",
                headers={"Authorization": "Bearer admin-token"},
            )

            self.assertEqual(response.status_code, 200)
            self.assertTrue(response.headers["content-type"].startswith(content_type))
            self.assertIn(
                f".{file_format}",
                response.headers["content-disposition"],
            )
            self.assertTrue(response.content.startswith(signature))
        self.assertEqual(mock_request.call_count, 3)
        self.assertEqual(
            mock_request.call_args.kwargs["params"]["is_buyer"],
            "eq.true",
        )

    @patch(
        "app.api.v1.admin._service_page",
        side_effect=[
            SupabaseAPIError(
                400,
                {
                    "code": "42703",
                    "message": "column profiles.avatar_url does not exist",
                },
            ),
            ([], 0),
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_users_falls_back_when_avatar_column_is_not_migrated(
        self,
        _mock_verify,
        mock_page,
    ):
        response = TestClient(app).get(
            "/api/v1/admin/users",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        first_select = mock_page.call_args_list[0].kwargs["params"]["select"]
        second_select = mock_page.call_args_list[1].kwargs["params"]["select"]
        self.assertIn("avatar_url", first_select)
        self.assertNotIn("avatar_url", second_select)

    @patch(
        "app.api.v1.admin._profile_request_with_optional_avatar",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "full_name": "Updated Buyer",
                "email": "buyer@example.com",
                "phone": "08123456789",
            }
        ],
    )
    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "is_buyer": True,
                "is_seller": False,
                "is_superadmin": False,
            }
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_update_managed_profile_fields(
        self,
        _mock_verify,
        mock_profile_lookup,
        mock_update,
    ):
        response = TestClient(app).patch(
            "/api/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030",
            headers={"Authorization": "Bearer admin-token"},
            json={"full_name": "Updated Buyer", "phone": "08123456789"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["full_name"], "Updated Buyer")
        mock_profile_lookup.assert_called_once()
        self.assertEqual(mock_update.call_args.args[0], "PATCH")
        self.assertEqual(
            mock_update.call_args.kwargs["payload"],
            {"full_name": "Updated Buyer", "phone": "08123456789"},
        )

    @patch(
        "app.api.v1.admin._profile_request_with_optional_avatar",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "is_buyer": True,
                "is_seller": False,
                "role": "pembeli",
            }
        ],
    )
    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "is_buyer": False,
                "is_seller": True,
                "is_superadmin": False,
            }
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_switch_seller_role_to_buyer(
        self,
        _mock_verify,
        _mock_profile_lookup,
        mock_update,
    ):
        response = TestClient(app).patch(
            "/api/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030",
            headers={"Authorization": "Bearer admin-token"},
            json={"role": "buyer"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["is_buyer"], True)
        self.assertEqual(response.json()["is_seller"], False)
        self.assertEqual(response.json()["role"], "pembeli")
        self.assertEqual(
            mock_update.call_args.kwargs["payload"],
            {
                "is_buyer": True,
                "is_seller": False,
                "role": "pembeli",
            },
        )

    @patch(
        "app.api.v1.admin._profile_request_with_optional_avatar",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "is_buyer": False,
                "is_seller": True,
                "role": "penjual",
            }
        ],
    )
    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "is_buyer": True,
                "is_seller": False,
                "is_superadmin": False,
            }
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_can_switch_buyer_role_to_seller(
        self,
        _mock_verify,
        _mock_profile_lookup,
        mock_update,
    ):
        response = TestClient(app).patch(
            "/api/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030",
            headers={"Authorization": "Bearer admin-token"},
            json={"role": "seller"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["is_buyer"], False)
        self.assertEqual(response.json()["is_seller"], True)
        self.assertEqual(response.json()["role"], "penjual")
        self.assertEqual(
            mock_update.call_args.kwargs["payload"],
            {
                "is_buyer": False,
                "is_seller": True,
                "role": "penjual",
            },
        )

    @patch(
        "app.api.v1.admin._service_request",
        return_value=[
            {
                "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                "is_buyer": False,
                "is_seller": False,
                "is_superadmin": True,
            }
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_cannot_delete_superadmin_profile(
        self,
        _mock_verify,
        mock_request,
    ):
        response = TestClient(app).delete(
            "/api/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 404)
        mock_request.assert_called_once()

    @patch(
        "app.api.v1.admin._service_request",
        side_effect=[
            [
                {
                    "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                    "is_buyer": True,
                    "is_seller": False,
                    "is_superadmin": False,
                }
            ],
            None,
            None,
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_admin_delete_removes_auth_user_and_profile(
        self,
        _mock_verify,
        mock_request,
    ):
        response = TestClient(app).delete(
            "/api/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030",
            headers={"Authorization": "Bearer admin-token"},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            [call.args[:2] for call in mock_request.call_args_list],
            [
                ("GET", "rest/v1/profiles"),
                ("DELETE", "auth/v1/admin/users/97af2609-0f47-4e8e-9f22-ec42bc43a030"),
                ("DELETE", "rest/v1/profiles"),
            ],
        )

    @patch(
        "app.api.v1.admin._service_request",
        side_effect=[
            [
                {
                    "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                    "is_buyer": True,
                    "is_seller": False,
                    "is_superadmin": False,
                },
                {
                    "id": "ae8f8005-570a-465e-9236-dd2225ae2457",
                    "is_buyer": False,
                    "is_seller": True,
                    "is_superadmin": False,
                },
            ],
            None,
            None,
            SupabaseAPIError(503, {"message": "Supabase is unavailable"}),
        ],
    )
    @patch(
        "app.api.v1.admin.verify_superadmin_access_token",
        return_value={
            "user_id": "admin-id",
            "email": "admin@example.com",
            "role": "superadmin",
        },
    )
    def test_bulk_delete_reports_partial_success(
        self,
        _mock_verify,
        _mock_request,
    ):
        response = TestClient(app).post(
            "/api/v1/admin/users/bulk-delete",
            headers={"Authorization": "Bearer admin-token"},
            json={
                "user_ids": [
                    "97af2609-0f47-4e8e-9f22-ec42bc43a030",
                    "ae8f8005-570a-465e-9236-dd2225ae2457",
                ]
            },
        )

        self.assertEqual(response.status_code, 207)
        self.assertEqual(
            response.json()["detail"]["deleted_ids"],
            ["97af2609-0f47-4e8e-9f22-ec42bc43a030"],
        )


if __name__ == "__main__":
    unittest.main()
