import unittest
from types import SimpleNamespace
from unittest.mock import patch
from uuid import UUID

from pydantic import ValidationError

from app.api.v1.admin import (
    AdminAiPolicyUpsert,
    add_ai_policy,
    remove_ai_policy,
)
from app.core.security import UserRole
from app.services.ai_policy import (
    _get_active_policy,
    create_ai_policy,
    delete_ai_policy,
    ensure_ai_policy_enabled,
    get_ai_policy_for_user,
    update_ai_policy,
)
from app.services.ai_agent import (
    _seller_offer_price_error,
    _seller_offer_region_error,
)


_GLOBAL_POLICY = {
    "id": "policy-global",
    "scope": "GLOBAL",
    "business_id": None,
    "agent_id": None,
    "name": "Global default",
    "ai_enabled": True,
    "max_discount_percent": None,
    "sales_regions": [],
    "offer_timeout_seconds": 300,
    "auto_approve_transactions": False,
    "rules": {},
    "is_active": True,
    "created_by": None,
    "created_at": "2026-12-26T00:00:00+00:00",
    "updated_at": "2026-12-26T00:00:00+00:00",
}

_BUSINESS_POLICY = {
    **_GLOBAL_POLICY,
    "id": "policy-business",
    "scope": "BUSINESS",
    "business_id": "business-id",
    "name": "Business rules",
    "max_discount_percent": 15,
    "sales_regions": ["Bandung"],
    "offer_timeout_seconds": 90,
    "rules": {"tone": "concise"},
}

_INPUT = {
    "scope": "BUSINESS",
    "business_id": "11111111-1111-4111-8111-111111111111",
    "agent_id": None,
    "name": "Seller policy",
    "ai_enabled": True,
    "max_discount_percent": 10,
    "sales_regions": ["Jakarta"],
    "offer_timeout_seconds": 120,
    "auto_approve_transactions": False,
    "rules": {"language": "id"},
    "is_active": True,
}


class AiPolicyTests(unittest.TestCase):
    @patch("app.services.ai_policy.supabase_service_request")
    def test_active_policy_query_uses_existing_table_scope_fields(self, mock_request):
        mock_request.return_value = [_GLOBAL_POLICY]

        result = _get_active_policy(scope="GLOBAL")

        self.assertEqual(result, _GLOBAL_POLICY)
        self.assertEqual(mock_request.call_args.args[1], "rest/v1/ai_policies")
        self.assertEqual(
            mock_request.call_args.kwargs["params"]["scope"],
            "eq.GLOBAL",
        )
        self.assertEqual(
            mock_request.call_args.kwargs["params"]["agent_id"],
            "is.null",
        )

    @patch("app.services.ai_policy.supabase_service_request")
    def test_business_policy_overrides_global_and_inherits_missing_limits(
        self,
        mock_request,
    ):
        global_policy = {
            **_GLOBAL_POLICY,
            "max_discount_percent": 20,
            "sales_regions": ["Jawa Barat"],
        }
        business_policy = {
            **_BUSINESS_POLICY,
            "max_discount_percent": None,
            "sales_regions": [],
        }
        mock_request.side_effect = [
            [global_policy],
            [{"id": "business-id"}],
            [business_policy],
        ]

        result = get_ai_policy_for_user(
            user_id="seller-id",
            role=UserRole.PENJUAL,
        )

        self.assertEqual(result["business_id"], "business-id")
        self.assertEqual(result["max_discount_percent"], 20)
        self.assertEqual(result["sales_regions"], ["Jawa Barat"])
        self.assertEqual(result["offer_timeout_seconds"], 90)
        self.assertEqual(result["rules"], {"tone": "concise"})

    @patch("app.services.ai_policy.supabase_service_request")
    def test_business_policy_can_disable_seller_ai(self, mock_request):
        mock_request.side_effect = [
            [_GLOBAL_POLICY],
            [{"id": "business-id"}],
            [{**_BUSINESS_POLICY, "ai_enabled": False}],
        ]
        policy = get_ai_policy_for_user(
            user_id="seller-id",
            role=UserRole.PENJUAL,
        )

        with self.assertRaises(PermissionError):
            ensure_ai_policy_enabled(policy, UserRole.PENJUAL)

    def test_global_role_switch_can_disable_one_chat_role(self):
        policy = {
            **_GLOBAL_POLICY,
            "global_enabled": True,
            "rules": {"buyer_enabled": False},
        }

        with self.assertRaises(PermissionError):
            ensure_ai_policy_enabled(policy, UserRole.PEMBELI)
        ensure_ai_policy_enabled(policy, UserRole.PENJUAL)

    def test_policy_validation_rejects_bad_scope_and_automatic_approval(self):
        with self.assertRaises(ValidationError):
            AdminAiPolicyUpsert(
                **{**_INPUT, "scope": "GLOBAL"},
            )
        with self.assertRaises(ValidationError):
            AdminAiPolicyUpsert(**{**_INPUT, "auto_approve_transactions": True})

    def test_seller_offer_obeys_discount_and_minimum_price_limits(self):
        policy = {"max_discount_percent": 15}
        product = {"price": 1000, "min_price": 800}

        self.assertIsNone(
            _seller_offer_price_error(
                policy=policy,
                offer_price=900,
                product=product,
            )
        )
        self.assertIn(
            "batas diskon",
            _seller_offer_price_error(
                policy=policy,
                offer_price=849,
                product=product,
            ),
        )
        self.assertIn(
            "product_id",
            _seller_offer_price_error(
                policy=policy,
                offer_price=900,
                product=None,
            ),
        )
        self.assertIn(
            "harga minimum produk",
            _seller_offer_price_error(
                policy={"max_discount_percent": None},
                offer_price=900,
                product={"price": 1000, "min_price": 950},
            ),
        )

    def test_seller_offer_must_match_configured_sales_region(self):
        policy = {"sales_regions": ["Bandung"]}

        self.assertIsNone(
            _seller_offer_region_error(
                policy=policy,
                location="Bandung Selatan",
            )
        )
        self.assertIsNotNone(
            _seller_offer_region_error(
                policy=policy,
                location="Jakarta",
            )
        )

    @patch("app.api.v1.admin.create_ai_policy")
    def test_admin_create_uses_verified_superadmin_identity(self, mock_create):
        mock_create.return_value = _BUSINESS_POLICY
        payload = AdminAiPolicyUpsert(**_INPUT)

        result = add_ai_policy(payload, {"user_id": "verified-admin-id"})

        self.assertEqual(result, _BUSINESS_POLICY)
        self.assertEqual(
            mock_create.call_args.kwargs["admin_id"],
            "verified-admin-id",
        )

    @patch("app.services.ai_policy.supabase_service_request")
    def test_create_and_update_persist_existing_policy_columns(self, mock_request):
        mock_request.side_effect = [[_BUSINESS_POLICY], [_BUSINESS_POLICY]]

        created = create_ai_policy(policy=_INPUT, admin_id="admin-id")
        updated = update_ai_policy(
            policy_id="11111111-1111-4111-8111-111111111111",
            policy=_INPUT,
        )

        self.assertEqual(created, _BUSINESS_POLICY)
        self.assertEqual(updated, _BUSINESS_POLICY)
        create_payload = mock_request.call_args_list[0].kwargs["payload"]
        update_payload = mock_request.call_args_list[1].kwargs["payload"]
        self.assertEqual(create_payload["created_by"], "admin-id")
        self.assertFalse(create_payload["auto_approve_transactions"])
        self.assertFalse(update_payload["auto_approve_transactions"])
        self.assertEqual(
            mock_request.call_args_list[1].kwargs["params"],
            {"id": "eq.11111111-1111-4111-8111-111111111111"},
        )

    @patch("app.api.v1.admin.delete_ai_policy")
    def test_admin_delete_uses_policy_id_and_verified_admin(self, mock_delete):
        response = remove_ai_policy(
            UUID("11111111-1111-4111-8111-111111111111"),
            {"user_id": "verified-admin-id"},
        )

        self.assertEqual(response.status_code, 204)
        mock_delete.assert_called_once_with(
            policy_id="11111111-1111-4111-8111-111111111111",
        )

    @patch("app.services.ai_policy.supabase_service_request")
    def test_delete_uses_existing_table_and_reports_missing_policy(self, mock_request):
        mock_request.return_value = [{"id": "policy-id"}]

        result = delete_ai_policy(policy_id="policy-id")

        self.assertEqual(result, {"id": "policy-id"})
        self.assertEqual(mock_request.call_args.args[:2], ("DELETE", "rest/v1/ai_policies"))
        self.assertEqual(mock_request.call_args.kwargs["params"], {"id": "eq.policy-id"})
        self.assertEqual(mock_request.call_args.kwargs["prefer"], "return=representation")

        mock_request.return_value = []
        with self.assertRaises(LookupError):
            delete_ai_policy(policy_id="missing")

    @patch("app.services.ai_agent.genai.Client")
    @patch("app.services.ai_agent.get_ai_policy_for_user")
    @patch("app.services.ai_agent.settings.gemini_api_key", "test-api-key")
    def test_policy_rules_are_added_to_ai_system_instruction(
        self,
        mock_get_policy,
        mock_client,
    ):
        mock_get_policy.return_value = {
            **_GLOBAL_POLICY,
            "global_enabled": True,
            "rules": {
                "language": "Use Indonesian.",
                "buyer_enabled": True,
                "custom_instructions": "Always be concise.",
            },
        }
        generated_configs = []

        def generate_content(**kwargs):
            generated_configs.append(kwargs["config"])
            return SimpleNamespace(text="Siap.")

        mock_client.return_value.models.generate_content.side_effect = generate_content

        from app.services.ai_agent import run_ai_chat

        run_ai_chat(
            message="Halo",
            history=[],
            user_id="buyer-id",
            user_name="Buyer",
            user_email="buyer@example.com",
            role=UserRole.PEMBELI,
        )

        self.assertIn("Use Indonesian.", generated_configs[0].system_instruction)
        self.assertIn("Always be concise.", generated_configs[0].system_instruction)


if __name__ == "__main__":
    unittest.main()
