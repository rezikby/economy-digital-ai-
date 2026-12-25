import unittest
from types import SimpleNamespace
from unittest.mock import patch

from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials

from app.api.v1.ai import _resolve_ai_caller
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError
from app.services.ai_agent import (
    _execute_staged_action,
    _get_platform_summary,
    _list_admin_products,
    _list_bulk_managed_users,
    _find_managed_users,
    _search_admin_products,
    _stage_buyer_invite,
    _stage_bulk_managed_user_action,
    _stage_managed_user_action,
    _validate_buyer_invite,
)


_ADMIN_ID = "b71a45f7-6307-4af6-9cc8-21b603072019"
_USER_ID = "97af2609-0f47-4e8e-9f22-ec42bc43a030"
_SECOND_USER_ID = "ae8f8005-570a-465e-9236-dd2225ae2457"


def _buyer_profile(**overrides):
    profile = {
        "id": _USER_ID,
        "full_name": "Budi Patih",
        "email": "budi@example.com",
        "account_status": "ACTIVE",
        "is_buyer": True,
        "is_seller": False,
        "is_superadmin": False,
    }
    return {**profile, **overrides}


class AiAgentAdminActionTests(unittest.TestCase):
    @patch("app.api.v1.ai.get_current_user")
    @patch("app.api.v1.ai.supabase_request")
    def test_profile_role_alone_cannot_grant_superadmin_ai_tools(
        self,
        mock_request,
        mock_get_current_user,
    ):
        mock_request.return_value = {
            "id": _USER_ID,
            "email": "user@example.com",
            "app_metadata": {"role": "buyer"},
        }
        mock_get_current_user.return_value = SimpleNamespace(
            id=_USER_ID,
            name="Buyer",
            email="user@example.com",
            role=UserRole.SUPERADMIN,
        )
        credentials = HTTPAuthorizationCredentials(
            scheme="Bearer",
            credentials="token",
        )

        with self.assertRaises(HTTPException) as raised:
            _resolve_ai_caller(credentials)

        self.assertEqual(raised.exception.status_code, 403)

    @patch("app.api.v1.ai.get_current_user")
    @patch("app.api.v1.ai.supabase_request")
    def test_active_app_metadata_is_required_for_superadmin_ai(
        self,
        mock_request,
        mock_get_current_user,
    ):
        mock_request.side_effect = [
            {
                "id": _ADMIN_ID,
                "email": "admin@example.com",
                "app_metadata": {"role": "superadmin", "status": "active"},
                "user_metadata": {"full_name": "Admin"},
            },
            [
                {"account_status": "ACTIVE"}
            ],
        ]
        credentials = HTTPAuthorizationCredentials(
            scheme="Bearer",
            credentials="token",
        )

        result = _resolve_ai_caller(credentials)

        self.assertEqual(result[0], _ADMIN_ID)
        self.assertEqual(result[3], UserRole.SUPERADMIN)
        mock_get_current_user.assert_not_called()
        self.assertEqual(mock_request.call_count, 2)

    @patch("app.api.v1.ai.get_current_user")
    @patch("app.api.v1.ai.supabase_request")
    def test_suspended_superadmin_profile_is_denied_even_with_active_auth_metadata(
        self,
        mock_request,
        mock_get_current_user,
    ):
        mock_request.side_effect = [
            {
                "id": _ADMIN_ID,
                "email": "admin@example.com",
                "app_metadata": {"role": "superadmin", "status": "active"},
            },
            [
                {"account_status": "SUSPENDED"}
            ],
        ]
        credentials = HTTPAuthorizationCredentials(
            scheme="Bearer",
            credentials="token",
        )

        with self.assertRaises(HTTPException) as raised:
            _resolve_ai_caller(credentials)

        self.assertEqual(raised.exception.status_code, 403)
        mock_get_current_user.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    def test_user_lookup_limits_results_to_buyer_or_seller_profiles(
        self,
        mock_request,
    ):
        mock_request.return_value = [_buyer_profile()]

        result = _find_managed_users("budi@example.com")

        self.assertEqual(result, [_buyer_profile()])
        params = mock_request.call_args.kwargs["params"]
        self.assertEqual(params["is_superadmin"], "eq.false")
        self.assertEqual(params["email"], "eq.budi@example.com")
        self.assertEqual(params["or"], "(is_buyer.eq.true,is_seller.eq.true)")

    def test_user_lookup_rejects_filter_syntax(self):
        with self.assertRaises(ValueError):
            _find_managed_users("budi@example.com),is_superadmin.eq.true")

    @patch("app.services.ai_agent.supabase_service_page")
    def test_admin_product_fetch_reads_all_rows_and_columns(self, mock_page):
        first_product = {
            "id": 1,
            "name": "Beras",
            "business_id": "business-1",
            "category_id": "category-1",
        }
        second_product = {
            "id": 2,
            "name": "Jagung",
            "quality": "Premium",
        }
        mock_page.side_effect = [
            ([first_product], 2),
            ([second_product], 2),
        ]

        products = _list_admin_products()

        self.assertEqual(products, [first_product, second_product])
        self.assertEqual(
            mock_page.call_args_list[0].kwargs["params"]["select"],
            "*",
        )
        self.assertEqual(
            [call.kwargs["offset"] for call in mock_page.call_args_list],
            [0, 1],
        )

    @patch("app.services.ai_agent._list_admin_products")
    @patch("app.services.ai_agent.supabase_service_page")
    def test_admin_product_default_page_does_not_fetch_every_product(
        self,
        mock_page,
        mock_list,
    ):
        products = [{"id": "product-1", "name": "Beras", "extra_column": "value"}]
        mock_page.return_value = (products, 51)

        result = _search_admin_products(
            kata_kunci="",
            kategori="",
            lokasi="",
            maks_harga=0,
            mulai_dari=0,
            jumlah=20,
        )

        self.assertEqual(result["products"], products)
        self.assertEqual(result["total"], 51)
        self.assertTrue(result["has_more"])
        mock_page.assert_called_once_with(
            "rest/v1/products",
            params={"select": "*", "order": "created_at.desc"},
            offset=0,
            limit=20,
        )
        mock_list.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_count")
    def test_platform_summary_uses_server_side_counts(self, mock_count):
        counts = {
            ("rest/v1/profiles", None): 100,
            ("rest/v1/profiles", "is_seller"): 25,
            ("rest/v1/products", None): 40,
            ("rest/v1/products", "stock"): 7,
            ("rest/v1/orders", None): 250,
            ("rest/v1/seller_applications", "status"): 3,
        }

        def count(resource, *, params):
            column = next(
                (
                    key
                    for key in ("is_seller", "stock", "status")
                    if key in params
                ),
                None,
            )
            return counts[(resource, column)]

        mock_count.side_effect = count

        result = _get_platform_summary()

        self.assertEqual(
            result,
            {
                "total_users": 100,
                "total_sellers": 25,
                "total_products": 40,
                "low_stock_products": 7,
                "total_orders": 250,
                "pending_seller_applications": 3,
            },
        )
        self.assertEqual(mock_count.call_count, 6)

    @patch("app.services.ai_agent._list_admin_products")
    def test_admin_product_search_returns_all_fields_and_paginates(
        self,
        mock_list,
    ):
        product = {
            "id": 1,
            "name": "Beras",
            "business_id": "business-1",
            "category_id": "category-1",
            "quality": "Premium",
            "extra_column": "searchable-value",
        }
        mock_list.return_value = [
            product,
            {"id": 2, "name": "Jagung", "extra_column": "searchable-value"},
        ]

        result = _search_admin_products(
            kata_kunci="searchable-value",
            kategori="",
            lokasi="",
            maks_harga=0,
            mulai_dari=0,
            jumlah=1,
        )

        self.assertEqual(result["columns"], [
            "id",
            "name",
            "business_id",
            "category_id",
            "quality",
            "extra_column",
        ])
        self.assertEqual(result["products"], [product])
        self.assertTrue(result["has_more"])
        self.assertEqual(result["total"], 2)

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent.supabase_service_request")
    def test_buyer_invite_stages_confirmation_without_password(
        self,
        mock_request,
        mock_stage,
    ):
        mock_request.return_value = []
        mock_stage.return_value = {"id": "action-id"}
        pending_actions = []

        result = _stage_buyer_invite(
            name="  Anisa Putri ",
            email=" ANISA@example.com ",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=pending_actions,
        )

        self.assertTrue(result["requires_approval"])
        staged = mock_stage.call_args.kwargs
        self.assertEqual(staged["tool_name"], "buat_pengguna_buyer")
        self.assertEqual(
            staged["payload"],
            {"name": "Anisa Putri", "email": "anisa@example.com"},
        )
        self.assertNotIn("password", staged["payload"])
        mock_request.assert_called_once()
        self.assertIn(
            {"label": "Jenis akun", "value": "Buyer"},
            staged["details"],
        )
        self.assertEqual(pending_actions, [{"id": "action-id"}])

    @patch("app.services.ai_agent._stage_pending_action")
    def test_buyer_invite_requires_valid_email(self, mock_stage):
        result = _stage_buyer_invite(
            name="Anisa",
            email="bukan email@example.com",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertFalse(result["ok"])
        self.assertIn("username Gmail saja", result["error"])
        mock_stage.assert_not_called()

    def test_buyer_invite_defaults_username_to_gmail(self):
        invite = _validate_buyer_invite("Buyer", " buyer01 ")

        self.assertEqual(str(invite.email), "buyer01@gmail.com")

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._stage_pending_action")
    def test_buyer_invite_gives_clear_error_for_short_gmail_username(
        self,
        mock_stage,
        mock_request,
    ):
        result = _stage_buyer_invite(
            name="Aku",
            email="aku",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertFalse(result["ok"])
        self.assertIn("minimal 6 karakter", result["error"])
        mock_request.assert_not_called()
        mock_stage.assert_not_called()

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent.supabase_service_request")
    def test_buyer_invite_shows_inferred_gmail_address_before_approval(
        self,
        mock_request,
        mock_stage,
    ):
        mock_request.return_value = []
        mock_stage.return_value = {"id": "action-id"}

        result = _stage_buyer_invite(
            name="Buyer",
            email="buyer01",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertIn("buyer01@gmail.com", result["message"])
        self.assertEqual(
            mock_stage.call_args.kwargs["payload"],
            {"name": "Buyer", "email": "buyer01@gmail.com"},
        )
        self.assertIn(
            {
                "label": "Catatan email",
                "value": (
                    "Domain @gmail.com ditambahkan otomatis karena email "
                    "dimasukkan sebagai username saja."
                ),
            },
            mock_stage.call_args.kwargs["details"],
        )

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_approved_buyer_invite_sends_email_without_password(
        self,
        mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [],
            {
                "id": _SECOND_USER_ID,
                "email": "anisa@example.com",
            },
        ]
        record = {
            "tool_name": "buat_pengguna_buyer",
            "user_id": _ADMIN_ID,
            "user_name": "Admin",
            "user_email": "admin@example.com",
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "name": "Anisa Putri",
                "email": "anisa@example.com",
            },
        }

        result, message = _execute_staged_action(record)

        self.assertEqual(result["created_user_id"], _SECOND_USER_ID)
        self.assertIn("berhasil dikirim", message)
        self.assertEqual(mock_request.call_count, 2)
        self.assertEqual(mock_request.call_args_list[0].args[:2], (
            "GET",
            "rest/v1/profiles",
        ))
        self.assertEqual(
            mock_request.call_args_list[1].args[:2],
            ("POST", "auth/v1/invite"),
        )
        self.assertEqual(
            mock_request.call_args_list[1].kwargs["payload"],
            {
                "email": "anisa@example.com",
                "data": {
                    "name": "Anisa Putri",
                    "full_name": "Anisa Putri",
                    "role": "pembeli",
                },
            },
        )
        mock_audit.assert_called_once()

    @patch("app.services.ai_agent.supabase_service_request")
    def test_buyer_invite_rejects_an_email_with_existing_profile(
        self,
        mock_request,
    ):
        mock_request.return_value = [{"id": _SECOND_USER_ID}]
        record = {
            "tool_name": "buat_pengguna_buyer",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "name": "Anisa Putri",
                "email": "anisa@example.com",
            },
        }

        with self.assertRaisesRegex(ValueError, "Email ini sudah digunakan"):
            _execute_staged_action(record)

        mock_request.assert_called_once()

    @patch("app.services.ai_agent.supabase_service_request")
    def test_buyer_invite_is_superadmin_only(self, mock_request):
        record = {
            "tool_name": "buat_pengguna_buyer",
            "user_id": _USER_ID,
            "role": UserRole.PEMBELI.value,
            "payload": {"name": "Anisa", "email": "anisa@example.com"},
        }

        with self.assertRaises(PermissionError):
            _execute_staged_action(record)

        mock_request.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_auth_trigger_failure_has_actionable_diagnostic(
        self,
        mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [],
            SupabaseAPIError(
                500,
                {"message": "Database error saving new user"},
            ),
        ]
        record = {
            "tool_name": "buat_pengguna_buyer",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "name": "Anisa Putri",
                "email": "anisa@example.com",
            },
        }

        with self.assertRaises(SupabaseAPIError) as raised:
            _execute_staged_action(record)

        self.assertIn("public.handle_new_auth_user", str(raised.exception))
        mock_audit.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_auth_invalid_email_error_explains_invalid_domain(
        self,
        mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [],
            SupabaseAPIError(
                422,
                {
                    "code": "email_address_invalid",
                    "message": 'Email address "buyer01@gmail.com" is invalid',
                },
            ),
        ]
        record = {
            "tool_name": "buat_pengguna_buyer",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "name": "Test",
                "email": "buyer01@gmail.com",
            },
        }

        with self.assertRaisesRegex(
            ValueError,
            "email_address_invalid \\(HTTP 422\\)",
        ):
            _execute_staged_action(record)

        mock_audit.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_auth_unauthorized_email_explains_default_smtp_restriction(
        self,
        mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [],
            SupabaseAPIError(
                422,
                {
                    "code": "email_address_not_authorized",
                    "message": "Email address not authorized",
                },
            ),
        ]
        record = {
            "tool_name": "buat_pengguna_buyer",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "name": "Rezi",
                "email": "buyer01@gmail.com",
            },
        }

        with self.assertRaisesRegex(ValueError, "SMTP bawaan"):
            _execute_staged_action(record)

        mock_audit.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_page")
    def test_bulk_user_lookup_fetches_all_pages_and_excludes_admins(
        self,
        mock_page,
    ):
        first_user = _buyer_profile()
        second_user = _buyer_profile(
            id=_SECOND_USER_ID,
            email="seller@example.com",
            account_status="SUSPENDED",
            is_buyer=False,
            is_seller=True,
        )
        first_user = _buyer_profile(account_status="SUSPENDED")
        mock_page.side_effect = [
            ([first_user], 2),
            ([second_user], 2),
        ]

        result = _list_bulk_managed_users(status="SUSPENDED")

        self.assertEqual(result, [first_user, second_user])
        self.assertEqual(
            [call.kwargs["offset"] for call in mock_page.call_args_list],
            [0, 1],
        )
        params = mock_page.call_args.kwargs["params"]
        self.assertEqual(params["account_status"], "eq.SUSPENDED")
        self.assertEqual(params["is_superadmin"], "eq.false")
        self.assertEqual(params["or"], "(is_buyer.eq.true,is_seller.eq.true)")

    @patch("app.services.ai_agent.supabase_service_page")
    def test_bulk_user_lookup_rejects_superadmin_role_mismatch(self, mock_page):
        mock_page.return_value = (
            [
                _buyer_profile(
                    role="superadmin",
                    is_superadmin=False,
                )
            ],
            1,
        )

        with self.assertRaisesRegex(RuntimeError, "akun yang tidak memenuhi"):
            _list_bulk_managed_users(status=None)

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._get_bulk_preview_businesses")
    @patch("app.services.ai_agent._list_bulk_managed_users")
    def test_bulk_delete_stages_count_scope_and_seller_business_preview(
        self,
        mock_list_users,
        mock_businesses,
        mock_stage,
    ):
        seller = _buyer_profile(
            id=_SECOND_USER_ID,
            is_buyer=False,
            is_seller=True,
            account_status="SUSPENDED",
        )
        mock_list_users.return_value = [
            seller,
            _buyer_profile(id=_USER_ID, account_status="SUSPENDED"),
        ]
        mock_businesses.return_value = {
            _SECOND_USER_ID: [
                {
                    "name": "Toko Budi",
                    "business_category": "Pakaian",
                    "address": "Bandung",
                    "phone": "08123456789",
                }
            ]
        }
        mock_stage.return_value = {"id": "action-id"}
        pending_actions = []

        result = _stage_bulk_managed_user_action(
            action="hapus_semua_akun_suspend",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=pending_actions,
        )

        self.assertTrue(result["requires_approval"])
        self.assertEqual(result["affected_count"], 2)
        staged = mock_stage.call_args.kwargs
        self.assertEqual(
            staged["payload"]["target_user_ids"],
            [_SECOND_USER_ID, _USER_ID],
        )
        self.assertEqual(staged["payload"]["bulk_operation"], "delete_suspended")
        self.assertIn(
            {
                "label": "Bisnis 1.1",
                "value": "Toko Budi; Pakaian; Bandung; 08123456789",
            },
            staged["details"],
        )
        self.assertIn(
            {"label": "Jumlah akun", "value": "2"},
            staged["details"],
        )

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._list_bulk_managed_users")
    def test_bulk_action_with_no_matching_accounts_is_not_staged(
        self,
        mock_list_users,
        mock_stage,
    ):
        mock_list_users.return_value = []

        result = _stage_bulk_managed_user_action(
            action="aktifkan_semua_akun_suspend",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertFalse(result["ok"])
        self.assertIn("Tidak ada akun", result["error"])
        mock_stage.assert_not_called()

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._get_bulk_preview_businesses")
    @patch("app.services.ai_agent._list_bulk_managed_users")
    def test_delete_all_stages_active_and_suspended_accounts(
        self,
        mock_list_users,
        _mock_businesses,
        mock_stage,
    ):
        mock_list_users.return_value = [
            _buyer_profile(account_status="ACTIVE"),
            _buyer_profile(
                id=_SECOND_USER_ID,
                is_buyer=False,
                is_seller=True,
                account_status="SUSPENDED",
            ),
        ]
        mock_stage.return_value = {"id": "action-id"}

        result = _stage_bulk_managed_user_action(
            action="hapus_semua_akun",
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertTrue(result["requires_approval"])
        self.assertEqual(result["affected_count"], 2)
        mock_list_users.assert_called_once_with(status=None)
        self.assertEqual(
            mock_stage.call_args.kwargs["payload"]["bulk_operation"],
            "delete_all",
        )

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._find_managed_users")
    @patch("app.services.ai_agent.supabase_service_request")
    def test_delete_stages_explicit_confirmation_for_exact_unique_user(
        self,
        mock_service_request,
        mock_find,
        mock_stage,
    ):
        mock_find.return_value = [_buyer_profile()]
        mock_stage.return_value = {"id": "action-id"}
        mock_service_request.return_value = []
        pending_actions = []

        result = _stage_managed_user_action(
            identifier="budi@example.com",
            action="hapus_pengguna",
            new_status=None,
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=pending_actions,
        )

        self.assertTrue(result["requires_approval"])
        self.assertEqual(result["target_user"]["id"], _USER_ID)
        self.assertEqual(pending_actions, [{"id": "action-id"}])
        kwargs = mock_stage.call_args.kwargs
        self.assertEqual(kwargs["tool_name"], "hapus_pengguna")
        self.assertIn("Tidak dapat dibatalkan", str(kwargs["details"]))
        self.assertEqual(kwargs["payload"], {"target_user_id": _USER_ID})

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._find_managed_users")
    @patch("app.services.ai_agent.supabase_service_request")
    def test_seller_delete_confirmation_includes_business_details(
        self,
        mock_service_request,
        mock_find,
        mock_stage,
    ):
        mock_find.return_value = [
            _buyer_profile(is_buyer=False, is_seller=True)
        ]
        mock_service_request.side_effect = [
            [
                {
                    "id": "business-id",
                    "name": "Toko Budi",
                    "business_category": "Pakaian",
                    "address": "Bandung",
                    "phone": "08123456789",
                }
            ]
        ]
        mock_stage.return_value = {"id": "action-id"}

        result = _stage_managed_user_action(
            identifier="budi@example.com",
            action="hapus_pengguna",
            new_status=None,
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertTrue(result["requires_approval"])
        details = mock_stage.call_args.kwargs["details"]
        self.assertIn({"label": "Bisnis 1", "value": "Toko Budi"}, details)
        self.assertIn({"label": "Kategori 1", "value": "Pakaian"}, details)
        self.assertIn({"label": "Alamat 1", "value": "Bandung"}, details)
        impact = next(item["value"] for item in details if item["label"] == "Dampak")
        self.assertIn("Bisnis", impact)
        self.assertEqual(mock_service_request.call_count, 1)

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._find_managed_users")
    @patch("app.services.ai_agent.supabase_service_request")
    def test_buyer_with_offers_can_stage_permanent_deletion(
        self,
        mock_service_request,
        mock_find,
        mock_stage,
    ):
        mock_find.return_value = [_buyer_profile()]
        mock_stage.return_value = {"id": "action-id"}

        result = _stage_managed_user_action(
            identifier="budi@example.com",
            action="hapus_pengguna",
            new_status=None,
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=[],
        )

        self.assertTrue(result["requires_approval"])
        self.assertEqual(result["target_user"]["id"], _USER_ID)
        self.assertIn("penawaran", str(mock_stage.call_args.kwargs["details"]))
        mock_service_request.assert_not_called()

    @patch("app.services.ai_agent._stage_pending_action")
    @patch("app.services.ai_agent._find_managed_users")
    def test_ambiguous_name_requires_a_unique_identifier(
        self,
        mock_find,
        mock_stage,
    ):
        mock_find.return_value = [
            _buyer_profile(),
            _buyer_profile(
                id="ae8f8005-570a-465e-9236-dd2225ae2457",
                email="budi2@example.com",
            ),
        ]
        pending_actions = []

        result = _stage_managed_user_action(
            identifier="Budi Patih",
            action="hapus_pengguna",
            new_status=None,
            user_id=_ADMIN_ID,
            user_name="Admin",
            user_email="admin@example.com",
            role=UserRole.SUPERADMIN,
            pending_actions=pending_actions,
        )

        self.assertFalse(result["ok"])
        self.assertEqual(len(result["matches"]), 2)
        self.assertEqual(pending_actions, [])
        mock_stage.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_delete_uses_atomic_database_cascade_rpc(
        self,
        mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [_buyer_profile()],
            None,
        ]
        record = {
            "tool_name": "hapus_pengguna",
            "user_id": _ADMIN_ID,
            "user_email": "admin@example.com",
            "role": UserRole.SUPERADMIN.value,
            "payload": {"target_user_id": _USER_ID},
        }

        result, message = _execute_staged_action(record)

        self.assertEqual(result["deleted_user_id"], _USER_ID)
        self.assertIn("berhasil dihapus permanen", message)
        self.assertEqual(
            [
                (item.args[0], item.args[1], item.kwargs.get("payload"))
                for item in mock_request.call_args_list
            ],
            [
                ("GET", "rest/v1/profiles", None),
                (
                    "POST",
                    "rest/v1/rpc/admin_delete_user_cascade",
                    {"p_user_id": _USER_ID},
                ),
            ],
        )
        self.assertEqual(mock_audit.call_args.kwargs["approval_status"], "APPROVED")

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_bulk_approval_calls_atomic_rpc_for_exact_target_snapshot(
        self,
        mock_audit,
        mock_request,
    ):
        target_ids = [_USER_ID, _SECOND_USER_ID]
        mock_request.return_value = len(target_ids)
        record = {
            "tool_name": "aktifkan_semua_akun_suspend",
            "user_id": _ADMIN_ID,
            "user_name": "Admin",
            "user_email": "admin@example.com",
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "target_user_ids": target_ids,
                "bulk_operation": "activate_suspended",
            },
        }

        result, message = _execute_staged_action(record)

        self.assertEqual(result["affected_count"], 2)
        self.assertIn("2 akun Buyer/Seller diaktifkan kembali", message)
        mock_request.assert_called_once_with(
            "POST",
            "rest/v1/rpc/admin_manage_accounts_bulk",
            payload={
                "p_user_ids": target_ids,
                "p_operation": "activate_suspended",
            },
        )
        self.assertEqual(mock_audit.call_args.kwargs["approval_status"], "APPROVED")

    @patch("app.services.ai_agent.supabase_service_request")
    def test_bulk_delete_approval_uses_delete_all_operation(self, mock_request):
        mock_request.return_value = 1
        record = {
            "tool_name": "hapus_semua_akun",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "target_user_ids": [_USER_ID],
                "bulk_operation": "delete_all",
            },
        }

        result, message = _execute_staged_action(record)

        self.assertEqual(result["affected_count"], 1)
        self.assertIn("1 akun Buyer/Seller dihapus permanen", message)
        self.assertEqual(
            mock_request.call_args_list[0].kwargs["payload"]["p_operation"],
            "delete_all",
        )

    @patch("app.services.ai_agent.supabase_service_request")
    def test_bulk_rpc_rejects_a_non_superadmin_actor(self, mock_request):
        record = {
            "tool_name": "hapus_semua_akun",
            "user_id": _USER_ID,
            "role": UserRole.PEMBELI.value,
            "payload": {
                "target_user_ids": [_USER_ID],
                "bulk_operation": "delete_all",
            },
        }

        with self.assertRaises(PermissionError):
            _execute_staged_action(record)

        mock_request.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_cascade_rpc_failure_is_not_reported_as_success(
        self,
        mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [_buyer_profile()],
            SupabaseAPIError(500, {"message": "cascade failed"}),
        ]
        record = {
            "tool_name": "hapus_pengguna",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {"target_user_id": _USER_ID},
        }

        with self.assertRaises(SupabaseAPIError):
            _execute_staged_action(record)

        mock_audit.assert_not_called()

    @patch("app.services.ai_agent.supabase_service_request")
    def test_delete_rejects_superadmin_target_without_deleting(self, mock_request):
        mock_request.return_value = [
            _buyer_profile(
                is_superadmin=True,
                is_buyer=False,
                is_seller=True,
            )
        ]
        record = {
            "tool_name": "hapus_pengguna",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {"target_user_id": _USER_ID},
        }

        with self.assertRaises(ValueError):
            _execute_staged_action(record)

        mock_request.assert_called_once()

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_suspend_can_be_reversed_by_approved_status_action(
        self,
        _mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [_buyer_profile()],
            [_buyer_profile(account_status="SUSPENDED")],
        ]
        record = {
            "tool_name": "atur_status_pengguna",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "target_user_id": _USER_ID,
                "new_status": "SUSPENDED",
            },
        }

        result, message = _execute_staged_action(record)

        self.assertEqual(result["account_status"], "SUSPENDED")
        self.assertIn("SUSPENDED", message)
        self.assertEqual(mock_request.call_args.args[0], "PATCH")
        self.assertEqual(
            mock_request.call_args.kwargs["payload"],
            {"account_status": "SUSPENDED"},
        )

    @patch("app.services.ai_agent.supabase_service_request")
    @patch("app.services.ai_agent._record_ai_audit")
    def test_suspended_account_can_be_reactivated(
        self,
        _mock_audit,
        mock_request,
    ):
        mock_request.side_effect = [
            [_buyer_profile(account_status="SUSPENDED")],
            [_buyer_profile(account_status="ACTIVE")],
        ]
        record = {
            "tool_name": "atur_status_pengguna",
            "user_id": _ADMIN_ID,
            "role": UserRole.SUPERADMIN.value,
            "payload": {
                "target_user_id": _USER_ID,
                "new_status": "ACTIVE",
            },
        }

        result, message = _execute_staged_action(record)

        self.assertEqual(result["account_status"], "ACTIVE")
        self.assertIn("ACTIVE", message)
        self.assertEqual(
            mock_request.call_args.kwargs["payload"],
            {"account_status": "ACTIVE"},
        )

    @patch("app.services.ai_agent.supabase_service_request")
    def test_account_mutation_requires_superadmin_actor(self, mock_request):
        record = {
            "tool_name": "hapus_pengguna",
            "user_id": _USER_ID,
            "role": UserRole.PEMBELI.value,
            "payload": {"target_user_id": _USER_ID},
        }

        with self.assertRaises(PermissionError):
            _execute_staged_action(record)

        mock_request.assert_not_called()

if __name__ == "__main__":
    unittest.main()
