import unittest
from contextlib import contextmanager
from unittest.mock import patch
from uuid import UUID

from fastapi.testclient import TestClient
from pydantic import ValidationError

from app.api.deps import get_current_user
from app.api.v1.pembeli import AcceptOfferRequest, CreateDirectOrderRequest
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError
from app.main import app
from app.models.user import User


BUYER_ID = "33333333-3333-4333-8333-333333333333"
SELLER_ID = "11111111-1111-4111-8111-111111111111"


def _buyer_user() -> User:
    return User(
        id=UUID(BUYER_ID),
        name="Pembeli Test",
        email="buyer@example.com",
        role=UserRole.PEMBELI,
        access_token="buyer-jwt",
    )


def _seller_user() -> User:
    return User(
        id=UUID(SELLER_ID),
        name="Penjual Test",
        email="seller@example.com",
        role=UserRole.PENJUAL,
        access_token="seller-jwt",
    )


@contextmanager
def _override_user(user: User):
    app.dependency_overrides[get_current_user] = lambda: user
    try:
        yield
    finally:
        app.dependency_overrides.pop(get_current_user, None)


class OrderLocationValidationTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)

    def tearDown(self):
        app.dependency_overrides.clear()

    def test_validates_coordinate_ranges_and_pairs(self):
        # Valid with coords
        req = CreateDirectOrderRequest(
            product_id="p1",
            quantity=1,
            shipping_address="Jl. Sudirman",
            shipping_latitude=-2.1316,
            shipping_longitude=106.1169,
        )
        self.assertEqual(req.shipping_latitude, -2.1316)

        # Valid without coords
        AcceptOfferRequest(shipping_address="Jl. Sudirman")

        # Half pair rejected
        with self.assertRaises(ValidationError):
            CreateDirectOrderRequest(
                product_id="p1",
                quantity=1,
                shipping_address="Jl. Sudirman",
                shipping_latitude=-2.1316,
            )

        with self.assertRaises(ValidationError):
            AcceptOfferRequest(
                shipping_address="Jl. Sudirman",
                shipping_longitude=106.1169,
            )

        # Out-of-bounds rejected
        with self.assertRaises(ValidationError):
            CreateDirectOrderRequest(
                product_id="p1",
                quantity=1,
                shipping_address="Jl. Sudirman",
                shipping_latitude=91.0,
                shipping_longitude=106.0,
            )
        with self.assertRaises(ValidationError):
            AcceptOfferRequest(
                shipping_address="Jl. Sudirman",
                shipping_latitude=0.0,
                shipping_longitude=181.0,
            )

    def test_create_direct_order_saves_shipping_coordinates(self):
        captured_payloads = []

        def fake_service_request(method, path, **kwargs):
            if path == "rest/v1/orders" and method == "POST":
                captured_payloads.append(kwargs.get("payload", {}))
                return [
                    {
                        "id": "order-1",
                        "buyer_id": BUYER_ID,
                        "seller_id": SELLER_ID,
                        "status": "PENDING_PAYMENT",
                        "total": 50000,
                        **kwargs.get("payload", {}),
                    }
                ]
            return []

        with (
            _override_user(_buyer_user()),
            patch(
                "app.api.v1.pembeli.supabase_request",
                side_effect=[
                    [
                        {
                            "id": "prod-1",
                            "seller_id": SELLER_ID,
                            "name": "Beras Organik",
                            "price": 25000,
                            "stock": 10,
                            "unit": "kg",
                        }
                    ],
                    [],  # order_items lookup
                ],
            ),
            patch(
                "app.api.v1.pembeli.supabase_service_request",
                side_effect=fake_service_request,
            ),
        ):
            resp = self.client.post(
                "/api/v1/pembeli/orders",
                json={
                    "product_id": "prod-1",
                    "quantity": 2,
                    "shipping_address": "Jl. Merdeka No. 1",
                    "shipping_latitude": -2.1316,
                    "shipping_longitude": 106.1169,
                    "phone": "08123456789",
                },
            )

        self.assertEqual(resp.status_code, 201)
        self.assertEqual(captured_payloads[0]["shipping_latitude"], -2.1316)
        self.assertEqual(captured_payloads[0]["shipping_longitude"], 106.1169)
        self.assertIn("shipping_location_updated_at", captured_payloads[0])

    def test_create_direct_order_falls_back_when_location_columns_missing(self):
        attempts = []

        def fake_service_request(method, path, **kwargs):
            if path == "rest/v1/orders" and method == "POST":
                payload = kwargs.get("payload", {})
                attempts.append(payload)
                if "shipping_latitude" in payload:
                    raise SupabaseAPIError(
                        400,
                        {
                            "code": "42703",
                            "message": "column shipping_latitude does not exist",
                        },
                    )
                return [
                    {
                        "id": "order-1",
                        "buyer_id": BUYER_ID,
                        "seller_id": SELLER_ID,
                        "status": "PENDING_PAYMENT",
                        "total": 25000,
                        **payload,
                    }
                ]
            return []

        with (
            _override_user(_buyer_user()),
            patch(
                "app.api.v1.pembeli.supabase_request",
                side_effect=[
                    [
                        {
                            "id": "prod-1",
                            "seller_id": SELLER_ID,
                            "name": "Beras Organik",
                            "price": 25000,
                            "stock": 10,
                            "unit": "kg",
                        }
                    ],
                    [],
                ],
            ),
            patch(
                "app.api.v1.pembeli.supabase_service_request",
                side_effect=fake_service_request,
            ),
        ):
            resp = self.client.post(
                "/api/v1/pembeli/orders",
                json={
                    "product_id": "prod-1",
                    "quantity": 1,
                    "shipping_address": "Jl. Merdeka No. 1",
                    "shipping_latitude": -2.1316,
                    "shipping_longitude": 106.1169,
                },
            )

        self.assertEqual(resp.status_code, 201)
        self.assertEqual(len(attempts), 2)
        self.assertNotIn("shipping_latitude", attempts[1])

    def test_order_tracking_is_scoped_to_owner(self):
        with (
            _override_user(_buyer_user()),
            patch(
                "app.api.v1.pembeli.supabase_service_request",
                return_value=[],
            ) as mock_req,
        ):
            resp = self.client.get("/api/v1/pembeli/orders/order-x/tracking")
        self.assertEqual(resp.status_code, 404)
        self.assertEqual(
            mock_req.call_args.kwargs["params"]["buyer_id"],
            f"eq.{BUYER_ID}",
        )

        with (
            _override_user(_seller_user()),
            patch(
                "app.api.v1.penjual.supabase_request",
                return_value=[],
            ) as mock_seller_req,
        ):
            resp_seller = self.client.get("/api/v1/penjual/orders/order-x/tracking")
        self.assertEqual(resp_seller.status_code, 404)
        self.assertEqual(
            mock_seller_req.call_args.kwargs["params"]["seller_id"],
            f"eq.{SELLER_ID}",
        )


if __name__ == "__main__":
    unittest.main()
