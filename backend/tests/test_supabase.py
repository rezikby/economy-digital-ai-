import unittest
from unittest.mock import patch

import httpx
from fastapi.security import HTTPAuthorizationCredentials

from app.api.deps import get_current_user
from app.api.v1.auth import login, register
from app.core.config import settings
from app.core.security import UserRole
from app.db.supabase import (
    SupabaseAPIError,
    supabase_count,
    supabase_request,
    supabase_service_count,
    supabase_service_page,
    supabase_service_request,
)
from app.schemas.user_schema import UserLogin, UserRegister


class SupabaseRequestTests(unittest.TestCase):
    def test_request_uses_user_token_and_publishable_key(self):
        response = httpx.Response(200, json=[{"id": "profile-id"}])
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(settings, "supabase_publishable_key", "sb_publishable_test"),
            patch("app.db.supabase.httpx.request", return_value=response) as request,
        ):
            result = supabase_request(
                "GET",
                "rest/v1/profiles",
                access_token="user-access-token",
                params={"select": "id"},
            )

        self.assertEqual(result, [{"id": "profile-id"}])
        self.assertEqual(
            request.call_args.kwargs["headers"],
            {
                "apikey": "sb_publishable_test",
                "Authorization": "Bearer user-access-token",
            },
        )
        self.assertEqual(
            request.call_args.args,
            ("GET", "https://project.supabase.co/rest/v1/profiles"),
        )

    def test_failed_response_preserves_status_and_error_code(self):
        response = httpx.Response(
            401,
            json={"code": "invalid_token", "message": "Token is invalid"},
        )
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(settings, "supabase_publishable_key", "sb_publishable_test"),
            patch("app.db.supabase.httpx.request", return_value=response),
        ):
            with self.assertRaises(SupabaseAPIError) as raised:
                supabase_request("GET", "auth/v1/user")

        self.assertEqual(raised.exception.status_code, 401)
        self.assertEqual(raised.exception.code, "invalid_token")

    def test_missing_configuration_fails_explicitly(self):
        with (
            patch.object(settings, "supabase_url", ""),
            patch.object(settings, "supabase_publishable_key", ""),
        ):
            with self.assertRaisesRegex(RuntimeError, "SUPABASE_URL"):
                supabase_request("GET", "auth/v1/user")

    def test_exact_count_uses_authenticated_head_request(self):
        response = httpx.Response(200, headers={"content-range": "0-0/23"})
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(settings, "supabase_publishable_key", "sb_publishable_test"),
            patch("app.db.supabase.httpx.request", return_value=response) as request,
        ):
            result = supabase_count(
                "rest/v1/profiles",
                access_token="user-access-token",
                params={"select": "id"},
            )

        self.assertEqual(result, 23)
        self.assertEqual(request.call_args.args[0], "HEAD")
        self.assertEqual(
            request.call_args.kwargs["headers"]["Authorization"],
            "Bearer user-access-token",
        )
        self.assertEqual(
            request.call_args.kwargs["headers"]["Prefer"],
            "count=exact",
        )

    def test_exact_count_rejects_missing_content_range(self):
        response = httpx.Response(200)
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(settings, "supabase_publishable_key", "sb_publishable_test"),
            patch("app.db.supabase.httpx.request", return_value=response),
        ):
            with self.assertRaises(SupabaseAPIError) as raised:
                supabase_count(
                    "rest/v1/profiles",
                    access_token="user-access-token",
                )

        self.assertEqual(raised.exception.status_code, 502)

    def test_service_request_uses_backend_only_service_role_key(self):
        response = httpx.Response(200, json=[{"id": "profile-id"}])
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(
                settings,
                "supabase_service_role_key",
                "service-role-secret",
            ),
            patch("app.db.supabase.httpx.request", return_value=response) as request,
        ):
            result = supabase_service_request(
                "GET",
                "rest/v1/profiles",
                params={"select": "id"},
            )

        self.assertEqual(result, [{"id": "profile-id"}])
        self.assertEqual(
            request.call_args.kwargs["headers"]["apikey"],
            "service-role-secret",
        )
        self.assertEqual(
            request.call_args.kwargs["headers"]["Authorization"],
            "Bearer service-role-secret",
        )

    def test_service_count_uses_exact_content_range(self):
        response = httpx.Response(200, headers={"content-range": "0-0/5"})
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(
                settings,
                "supabase_service_role_key",
                "service-role-secret",
            ),
            patch("app.db.supabase.httpx.request", return_value=response) as request,
        ):
            result = supabase_service_count("rest/v1/profiles")

        self.assertEqual(result, 5)
        self.assertEqual(
            request.call_args.kwargs["headers"]["Authorization"],
            "Bearer service-role-secret",
        )

    def test_service_page_returns_rows_and_exact_count_in_one_request(self):
        response = httpx.Response(
            206,
            json=[{"id": "profile-id"}],
            headers={"content-range": "15-29/42"},
        )
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(
                settings,
                "supabase_service_role_key",
                "service-role-secret",
            ),
            patch("app.db.supabase.httpx.request", return_value=response) as request,
        ):
            result = supabase_service_page(
                "rest/v1/profiles",
                params={"select": "id"},
                offset=15,
                limit=15,
            )

        self.assertEqual(result, ([{"id": "profile-id"}], 42))
        self.assertEqual(request.call_args.args[0], "GET")
        self.assertEqual(request.call_args.kwargs["headers"]["Prefer"], "count=exact")
        self.assertEqual(request.call_args.kwargs["headers"]["Range"], "15-29")

    def test_service_page_requires_exact_count_header(self):
        response = httpx.Response(200, json=[])
        with (
            patch.object(settings, "supabase_url", "https://project.supabase.co"),
            patch.object(
                settings,
                "supabase_service_role_key",
                "service-role-secret",
            ),
            patch("app.db.supabase.httpx.request", return_value=response),
        ):
            with self.assertRaises(SupabaseAPIError) as raised:
                supabase_service_page(
                    "rest/v1/profiles",
                    params={"select": "id"},
                    offset=0,
                    limit=15,
                )

        self.assertEqual(raised.exception.status_code, 502)

    def test_registration_never_assigns_superadmin(self):
        auth_user = {
            "id": "97af2609-0f47-4e8e-9f22-ec42bc43a030",
            "email": "admin@example.com",
        }
        with patch(
            "app.api.v1.auth.supabase_request", return_value=auth_user
        ) as request:
            response = register(
                UserRegister(
                    name="Admin User",
                    email="admin@example.com",
                    password="secure-password",
                    role=UserRole.SUPERADMIN,
                )
            )

        self.assertEqual(response.role, UserRole.PEMBELI)
        self.assertEqual(request.call_args.kwargs["payload"]["data"]["role"], "pembeli")

    def test_login_returns_supabase_access_token(self):
        with patch(
            "app.api.v1.auth.supabase_request",
            return_value={"access_token": "supabase-user-token"},
        ) as request:
            response = login(
                UserLogin(email="user@example.com", password="secure-password")
            )

        self.assertEqual(response.access_token, "supabase-user-token")
        self.assertEqual(request.call_args.args, ("POST", "auth/v1/token"))
        self.assertEqual(request.call_args.kwargs["params"], {"grant_type": "password"})

    def test_current_user_is_loaded_from_supabase_profile(self):
        auth_user = {"id": "97af2609-0f47-4e8e-9f22-ec42bc43a030"}
        profile = {
            "id": auth_user["id"],
            "name": "Seller",
            "email": "seller@example.com",
            "role": "penjual",
        }
        with patch(
            "app.api.deps.supabase_request",
            side_effect=[auth_user, [profile]],
        ) as request:
            user = get_current_user(
                HTTPAuthorizationCredentials(
                    scheme="Bearer",
                    credentials="supabase-user-token",
                )
            )

        self.assertEqual(str(user.id), auth_user["id"])
        self.assertEqual(user.role, UserRole.PENJUAL)
        self.assertEqual(user.access_token, "supabase-user-token")
        self.assertNotIn("access_token", user.model_dump())
        self.assertEqual(request.call_count, 2)


if __name__ == "__main__":
    unittest.main()
